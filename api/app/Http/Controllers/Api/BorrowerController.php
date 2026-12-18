<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Borrower;
use App\Models\BorrowerDocument;
use App\Models\Loan;
use App\Models\Payment;
use App\Services\DocumentNumberGenerator;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpFoundation\StreamedResponse;

class BorrowerController extends Controller
{
    public function index(Request $request)
    {
        $query = Borrower::query()
            ->withCount(['loans as active_loans' => fn ($q) => $q->whereIn('status', ['active', 'overdue'])])
            ->withSum(['loans as total_outstanding' => fn ($q) => $q->whereIn('status', ['active', 'overdue'])],
                \DB::raw('outstanding_principal + outstanding_interest + outstanding_penalty'));

        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('first_name', 'like', "%{$search}%")
                    ->orWhere('last_name', 'like', "%{$search}%")
                    ->orWhere('reference_no', 'like', "%{$search}%")
                    ->orWhere('phone', 'like', "%{$search}%");
            });
        }
        if ($status = $request->string('status')->trim()->toString()) {
            $query->where('status', $status);
        }

        $dir = $request->string('sort_dir')->toString() === 'asc' ? 'asc' : 'desc';
        $sort = match ($request->string('sort_by')->toString()) {
            'name' => 'last_name',
            'created_at' => 'created_at',
            default => 'created_at',
        };

        return $query->orderBy($sort, $dir)
            ->paginate($this->perPage($request, 20));
    }

    public function show(Borrower $borrower)
    {
        return ['data' => $borrower->loadCount(['loans as active_loans' => fn ($q) => $q->whereIn('status', ['active', 'overdue'])])];
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'first_name' => ['required', 'string', 'max:120'],
            'middle_name' => ['nullable', 'string', 'max:120'],
            'last_name' => ['required', 'string', 'max:120'],
            'phone' => ['required', 'string', 'max:32'],
            'email' => ['nullable', 'email', 'max:160'],
            'address' => ['nullable', 'string', 'max:255'],
            'notes' => ['nullable', 'string'],
            'branch_id' => [
                'nullable',
                'integer',
                Rule::exists('branches', 'id')->where(
                    fn ($query) => $query->where(
                        'organization_id',
                        $request->user()->organization_id,
                    ),
                ),
            ],
        ]);

        $branchRestriction = $request->user()->branchRestriction();
        if ($branchRestriction !== null) {
            if (
                isset($data['branch_id'])
                && (int) $data['branch_id'] !== $branchRestriction
            ) {
                throw ValidationException::withMessages([
                    'branch_id' => ['You can only create borrowers for your assigned branch.'],
                ]);
            }
            $data['branch_id'] = $branchRestriction;
        }

        $borrower = DB::transaction(function () use ($data) {
            $data['reference_no'] = app(DocumentNumberGenerator::class)
                ->borrowerReference((int) auth()->user()->organization_id);

            return Borrower::create($data);
        });
        ActivityLog::record('borrower.created', 'borrower', $borrower->id);

        return response()->json(['data' => $borrower], 201);
    }

    public function update(Request $request, Borrower $borrower)
    {
        $data = $request->validate([
            'first_name' => ['sometimes', 'string', 'max:120'],
            'middle_name' => ['nullable', 'string', 'max:120'],
            'last_name' => ['sometimes', 'string', 'max:120'],
            'phone' => ['sometimes', 'string', 'max:32'],
            'email' => ['nullable', 'email', 'max:160'],
            'address' => ['nullable', 'string', 'max:255'],
            'status' => ['sometimes', 'in:active,inactive,blacklisted'],
            'risk_level' => ['sometimes', 'in:normal,watch,blacklisted'],
            'notes' => ['nullable', 'string'],
            'branch_id' => [
                'nullable',
                'integer',
                Rule::exists('branches', 'id')->where(
                    fn ($query) => $query->where(
                        'organization_id',
                        $request->user()->organization_id,
                    ),
                ),
            ],
        ]);

        $branchRestriction = $request->user()->branchRestriction();
        if (
            $branchRestriction !== null
            && array_key_exists('branch_id', $data)
            && (int) ($data['branch_id'] ?? 0) !== $branchRestriction
        ) {
            throw ValidationException::withMessages([
                'branch_id' => ['You can only manage borrowers for your assigned branch.'],
            ]);
        }

        $riskBefore = $borrower->risk_level;
        $before = $borrower->getAttributes();
        $branchBefore = $borrower->branch_id === null ? null : (int) $borrower->branch_id;
        $branchAfter = array_key_exists('branch_id', $data)
            ? ($data['branch_id'] === null ? null : (int) $data['branch_id'])
            : $branchBefore;
        $branchChanged = $branchAfter !== $branchBefore;
        $transferredLoans = 0;
        $transferredPayments = 0;

        DB::transaction(function () use (
            $borrower,
            $data,
            $branchChanged,
            $branchAfter,
            &$transferredLoans,
            &$transferredPayments,
        ) {
            $borrower->update($data);

            if ($branchChanged) {
                $transferredLoans = Loan::withoutGlobalScopes()
                    ->where('organization_id', $borrower->organization_id)
                    ->where('borrower_id', $borrower->id)
                    ->update(['branch_id' => $branchAfter]);
                $transferredPayments = Payment::withoutGlobalScopes()
                    ->where('organization_id', $borrower->organization_id)
                    ->where('borrower_id', $borrower->id)
                    ->update(['branch_id' => $branchAfter]);
            }
        });

        $meta = ['changes' => ActivityLog::diff($borrower, $before) ?: null];
        if (array_key_exists('risk_level', $data) && $borrower->risk_level !== $riskBefore) {
            $meta['risk_transition'] = ['from' => $riskBefore, 'to' => $borrower->risk_level];
        }
        if ($branchChanged) {
            $meta['branch_transfer'] = [
                'from' => $branchBefore,
                'to' => $branchAfter,
                'loans' => $transferredLoans,
                'payments' => $transferredPayments,
            ];
        }
        ActivityLog::record('borrower.updated', 'borrower', $borrower->id, array_filter($meta));

        return ['data' => $borrower->fresh()];
    }

    public function documents(Borrower $borrower)
    {
        return ['data' => $borrower->documents()->latest()->get()];
    }

    public function storeDocument(
        Request $request,
        Borrower $borrower,
    ): JsonResponse {
        $request->validate([
            'file' => ['required', 'file', 'mimes:pdf,jpg,jpeg,png', 'max:10240'],
            'type' => ['nullable', 'string', 'max:32'],
        ]);

        $path = $request->file('file')->store(
            "org/{$borrower->organization_id}/borrowers/{$borrower->id}",
            'local', // private disk — downloads go through the API (§A7)
        );

        $doc = BorrowerDocument::create([
            'borrower_id' => $borrower->id,
            'name' => $request->file('file')->getClientOriginalName(),
            'type' => $request->string('type', 'document')->toString(),
            'path' => $path,
            'size_bytes' => $request->file('file')->getSize(),
        ]);

        ActivityLog::record('document.uploaded', 'borrower', $borrower->id, [
            'document_id' => $doc->id,
            'name' => $doc->name,
            'type' => $doc->type,
            'size_bytes' => $doc->size_bytes,
        ]);

        return response()->json(['data' => $doc], 201);
    }

    public function downloadDocument(BorrowerDocument $document): StreamedResponse
    {
        $borrower = Borrower::withoutGlobalScopes()
            ->whereKey($document->borrower_id)
            ->first(['id', 'organization_id', 'branch_id']);

        abort_unless(
            $borrower !== null
                && (int) $borrower->organization_id === (int) auth()->user()->organization_id,
            404,
        );
        $branchRestriction = auth()->user()->branchRestriction();
        abort_unless(
            $branchRestriction === null || (int) $borrower->branch_id === $branchRestriction,
            404,
        );

        return Storage::disk('local')->download($document->path, $document->name);
    }

    public function loans(Request $request, Borrower $borrower)
    {
        return $borrower->loans()
            ->latest()
            ->paginate($this->perPage($request, 20));
    }

    public function payments(Request $request, Borrower $borrower)
    {
        return $borrower->payments()
            ->where('status', '!=', 'reversed')
            ->latest('paid_at')
            ->paginate($this->perPage($request, 20));
    }
}
