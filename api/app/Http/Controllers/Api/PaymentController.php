<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Loan;
use App\Models\Payment;
use App\Services\PaymentService;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class PaymentController extends Controller
{
    public function __construct(private readonly PaymentService $payments) {}

    public function index(Request $request)
    {
        $this->authorizePermission($request, 'payments.view');

        $query = Payment::query()->with(['loan', 'borrower', 'collector']);

        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('receipt_no', 'like', "%{$search}%")
                    ->orWhereHas('borrower', fn ($b) => $b->where('first_name', 'like', "%{$search}%")
                        ->orWhere('last_name', 'like', "%{$search}%"));
            });
        }
        foreach (['method', 'status'] as $filter) {
            if ($value = $request->string($filter)->trim()->toString()) {
                $query->where($filter, $value);
            }
        }
        if ($from = $request->string('from')->trim()->toString()) {
            $query->whereDate('paid_at', '>=', $from);
        }
        if ($to = $request->string('to')->trim()->toString()) {
            $query->whereDate('paid_at', '<=', $to);
        }

        return $query->latest('paid_at')
            ->paginate($this->perPage($request, 20));
    }

    public function show(Request $request, Payment $payment)
    {
        $this->authorizePermission($request, 'payments.view');

        return ['data' => $payment->load(['loan', 'borrower', 'collector'])];
    }

    public function preview(Request $request)
    {
        $this->authorizePermission($request, 'payments.view');

        $data = $request->validate([
            'loan_id' => [
                'required',
                Rule::exists('loans', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id),
                ),
            ],
            'amount' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
            'schedule_allocations' => ['sometimes', 'array', 'min:1'],
            'schedule_allocations.*.schedule_id' => ['required', 'integer', 'distinct'],
            'schedule_allocations.*.amount' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
        ]);

        $loan = Loan::findOrFail($data['loan_id']);

        return ['data' => $this->payments->preview(
            $loan,
            (float) $data['amount'],
            $data['schedule_allocations'] ?? null,
        )];
    }

    public function store(Request $request)
    {
        $this->authorizePermission($request, 'payments.record');

        $data = $request->validate([
            'loan_id' => [
                'required',
                Rule::exists('loans', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id),
                ),
            ],
            'amount' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
            'idempotency_key' => ['nullable', 'string', 'max:100'],
            'method' => ['nullable', 'in:cash,gcash,bank_transfer,qrph,check'],
            'bank_account_id' => [
                'nullable',
                Rule::exists('bank_accounts', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id),
                ),
            ],
            'paid_at' => ['nullable', 'date', 'before_or_equal:today'],
            'notes' => ['nullable', 'string', 'max:1000'],
            'schedule_allocations' => ['sometimes', 'array', 'min:1'],
            'schedule_allocations.*.schedule_id' => ['required', 'integer', 'distinct'],
            'schedule_allocations.*.amount' => ['required', 'numeric', 'decimal:0,2', 'min:0.01'],
        ]);

        if (
            isset($data['bank_account_id'])
            && ($data['method'] ?? 'cash') !== 'bank_transfer'
        ) {
            throw ValidationException::withMessages([
                'bank_account_id' => ['A bank account can only be attached to a bank transfer payment.'],
            ]);
        }

        $loan = Loan::findOrFail($data['loan_id']);
        $payment = $this->payments->post($loan, $data, auth()->id());

        return response()->json(['data' => $payment], 201);
    }

    public function reverse(Request $request, Payment $payment)
    {
        $user = auth()->user();
        $perms = $user->resolvedPermissions();
        abort_unless(
            in_array('*', $perms) || in_array('payments.reverse', $perms),
            403,
            'You do not have permission to reverse payments.',
        );

        $data = $request->validate(['reason' => ['required', 'string', 'max:500']]);

        return ['data' => $this->payments->reverse($payment, $data['reason'], $user->id)];
    }

    private function authorizePermission(Request $request, string $permission): void
    {
        $perms = $request->user()->resolvedPermissions();
        abort_unless(
            in_array('*', $perms) || in_array($permission, $perms),
            403,
            'You do not have permission to perform this action.',
        );
    }
}
