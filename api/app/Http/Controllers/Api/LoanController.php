<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Loan;
use App\Models\LoanProduct;
use App\Services\LoanService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class LoanController extends Controller
{
    public function __construct(private readonly LoanService $loans) {}

    public function index(Request $request)
    {
        $query = Loan::query()->with(['borrower', 'product']);

        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('loan_no', 'like', "%{$search}%")
                    ->orWhereHas('borrower', fn ($b) =>
                        $b->where('first_name', 'like', "%{$search}%")
                            ->orWhere('last_name', 'like', "%{$search}%"));
            });
        }
        if ($status = $request->string('status')->trim()->toString()) {
            $statuses = array_filter(array_map('trim', explode(',', $status)));
            $query->whereIn('status', $statuses);
        }
        if ($product = $request->string('product')->trim()->toString()) {
            $query->whereHas('product', fn ($p) => $p->where('name', $product));
        }

        $dir = $request->string('sort_dir')->toString() === 'asc' ? 'asc' : 'desc';
        return $query->latest('created_at', $dir === 'asc' ? 'asc' : 'desc')
            ->paginate((int) $request->integer('per_page', 20));
    }

    public function show(Loan $loan)
    {
        return ['data' => $loan->load(['borrower', 'product', 'schedules'])];
    }

    public function store(Request $request)
    {
        $data = $request->validate([
            'borrower_id' => ['required', 'exists:borrowers,id'],
            'loan_product_id' => ['required', 'exists:loan_products,id'],
            'principal' => ['required', 'numeric', 'min:1'],
            'term_months' => ['required', 'integer', 'min:1', 'max:120'],
            'disbursement_date' => ['nullable', 'date'],
            'notes' => ['nullable', 'string'],
            'comaker_name' => ['nullable', 'string', 'max:255'],
            'comaker_phone' => ['nullable', 'string', 'max:32'],
            'comaker_relation' => ['nullable', 'string', 'max:64'],
            'collateral_type' => ['nullable', 'string', 'max:64'],
            'collateral_description' => ['nullable', 'string', 'max:1000'],
            'collateral_value' => ['nullable', 'numeric', 'min:0'],
        ]);

        $borrower = \App\Models\Borrower::findOrFail($data['borrower_id']);
        abort_if(
            $borrower->risk_level === 'blacklisted',
            422,
            'This borrower is blacklisted. Clear their risk level in the borrower profile before granting a new loan.',
        );

        $product = LoanProduct::findOrFail($data['loan_product_id']);
        $interest = round(
            $product->interest_type === 'diminishing'
                ? $data['principal'] * ($product->interest_rate / 100 / 12)
                    * (($data['term_months'] + 1) / 2)
                : $data['principal'] * ($product->interest_rate / 100)
                    * ($data['term_months'] / 12),
            2,
        );

        $loan = Loan::create([
            'borrower_id' => $data['borrower_id'],
            'loan_product_id' => $product->id,
            'loan_no' => $this->nextLoanNo(),
            'principal' => $data['principal'],
            'interest_rate' => $product->interest_rate,
            'interest_type' => $product->interest_type,
            'penalty_rate' => $product->penalty_rate,
            'interest_amount' => $interest,
            'total_payable' => $data['principal'] + $interest,
            'outstanding_principal' => $data['principal'],
            'outstanding_interest' => $interest,
            'term_months' => $data['term_months'],
            'status' => 'pending',
            'notes' => $data['notes'] ?? null,
            'comaker_name' => $data['comaker_name'] ?? null,
            'comaker_phone' => $data['comaker_phone'] ?? null,
            'comaker_relation' => $data['comaker_relation'] ?? null,
            'collateral_type' => $data['collateral_type'] ?? null,
            'collateral_description' => $data['collateral_description'] ?? null,
            'collateral_value' => $data['collateral_value'] ?? null,
        ]);

        ActivityLog::record('loan.applied', Loan::class, $loan->id);
        return response()->json(['data' => $loan->load('borrower', 'product')], 201);
    }

    public function approve(Loan $loan)
    {
        $this->authorizePermission('loans.approve');
        return ['data' => $this->loans->approve($loan, auth()->id())];
    }

    public function reject(Request $request, Loan $loan)
    {
        $this->authorizePermission('loans.approve');
        abort_if($loan->status !== 'pending', 422, 'Loan is not pending.');

        $loan->update([
            'status' => 'rejected',
            'notes' => trim(($loan->notes ?? '') . "\nRejected: " . $request->string('reason', '')),
        ]);
        ActivityLog::record('loan.rejected', Loan::class, $loan->id);
        return ['data' => $loan->fresh()];
    }

    public function schedule(Loan $loan)
    {
        return ['data' => $loan->schedules()->orderBy('installment_no')->get()];
    }

    public function settle(Request $request, Loan $loan)
    {
        $data = $request->validate([
            'amount' => ['required', 'numeric', 'min:1'],
            'method' => ['nullable', 'string', 'max:24'],
        ]);

        return ['data' => $this->loans->settle($loan, (float) $data['amount'])];
    }

    public function restructure(Request $request, Loan $loan)
    {
        $this->authorizePermission('loans.restructure');
        $data = $request->validate([
            'term_months' => ['required', 'integer', 'min:1', 'max:120'],
            'interest_rate' => ['required', 'numeric', 'min:0', 'max:100'],
            'reason' => ['required', 'string', 'max:500'],
        ]);

        return ['data' => $this->loans->restructure(
            $loan,
            (int) $data['term_months'],
            (float) $data['interest_rate'],
            $data['reason'],
        )];
    }

    public function writeOff(Request $request, Loan $loan)
    {
        $this->authorizePermission('loans.writeoff');
        $data = $request->validate([
            'reason' => ['required', 'string', 'max:1000'],
        ]);

        return ['data' => app(\App\Services\WriteOffService::class)->writeOff(
            $loan, $data['reason'], auth()->id(),
        )];
    }

    public function promises(Loan $loan)
    {
        return ['data' => $loan->promises()->with('creator')->latest()->get()];
    }

    public function storePromise(Request $request, Loan $loan)
    {
        $data = $request->validate([
            'promised_date' => ['required', 'date', 'after_or_equal:today'],
            'amount' => ['nullable', 'numeric', 'min:0'],
            'note' => ['nullable', 'string', 'max:500'],
        ]);

        $promise = \App\Models\PromiseToPay::create([
            'organization_id' => $loan->organization_id,
            'loan_id' => $loan->id,
            'borrower_id' => $loan->borrower_id,
            'promised_date' => $data['promised_date'],
            'amount' => $data['amount'] ?? null,
            'note' => $data['note'] ?? '',
            'status' => 'open',
            'created_by' => auth()->id(),
        ]);

        ActivityLog::record('promise.created', \App\Models\PromiseToPay::class, $promise->id, [
            'loan_id' => $loan->id,
            'promised_date' => $data['promised_date'],
        ]);

        return response()->json(['data' => $promise], 201);
    }

    public function products(Request $request)
    {
        return LoanProduct::where('is_active', true)
            ->orderBy('name')
            ->paginate((int) $request->integer('per_page', 50));
    }

    public function productDetail(LoanProduct $loanProduct)
    {
        return ['data' => $loanProduct];
    }

    private function nextLoanNo(): string
    {
        $orgId = auth()->user()->organization_id;
        $count = Loan::withoutGlobalScopes()
            ->where('organization_id', $orgId)
            ->count() + 1;
        return sprintf('LN-%s-%05d', now()->format('y'), $count);
    }

    private function authorizePermission(string $permission): void
    {
        $user = auth()->user();
        $perms = $user->resolvedPermissions();
        abort_unless(
            in_array('*', $perms) || in_array($permission, $perms),
            403,
            'You do not have permission to perform this action.',
        );
    }
}
