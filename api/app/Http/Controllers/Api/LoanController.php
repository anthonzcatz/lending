<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Borrower;
use App\Models\Loan;
use App\Models\LoanProduct;
use App\Models\PromiseToPay;
use App\Services\DocumentNumberGenerator;
use App\Services\LoanService;
use App\Services\RepaymentScheduleService;
use App\Services\WriteOffService;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class LoanController extends Controller
{
    public function __construct(
        private readonly LoanService $loans,
        private readonly RepaymentScheduleService $repaymentSchedules,
    ) {}

    public function index(Request $request)
    {
        $this->authorizePermission('loans.view');

        $query = Loan::query()->with(['borrower', 'product']);

        if ($search = $request->string('search')->trim()->toString()) {
            $query->where(function ($q) use ($search) {
                $q->where('loan_no', 'like', "%{$search}%")
                    ->orWhereHas('borrower', fn ($b) => $b->where('first_name', 'like', "%{$search}%")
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

        return $query->orderBy('created_at', $dir)
            ->paginate($this->perPage($request, 20));
    }

    public function show(Loan $loan)
    {
        $this->authorizePermission('loans.view');

        return ['data' => $loan->load(['borrower', 'product', 'schedules'])];
    }

    public function store(Request $request)
    {
        $this->authorizePermission('loans.create');

        $data = $request->validate([
            'borrower_id' => [
                'required',
                Rule::exists('borrowers', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id),
                ),
            ],
            'loan_product_id' => [
                'required',
                Rule::exists('loan_products', 'id')->where(
                    fn ($query) => $query->where('organization_id', $request->user()->organization_id),
                ),
            ],
            'principal' => ['required', 'numeric', 'decimal:0,2', 'min:1'],
            'term_months' => ['required', 'integer', 'min:1', 'max:120'],
            'planned_disbursement_date' => ['nullable', 'date_format:Y-m-d'],
            'disbursement_date' => ['nullable', 'date_format:Y-m-d'],
            'repayment_frequency' => [
                'nullable',
                'in:weekly,every_15_days,monthly',
            ],
            'first_payment_date' => ['nullable', 'date_format:Y-m-d'],
            'repayment_day_of_month' => [
                'nullable',
                'integer',
                'between:1,31',
            ],
            'notes' => ['nullable', 'string'],
            'comaker_name' => ['nullable', 'string', 'max:255'],
            'comaker_phone' => ['nullable', 'string', 'max:32'],
            'comaker_relation' => ['nullable', 'string', 'max:64'],
            'collateral_type' => ['nullable', 'string', 'max:64'],
            'collateral_description' => ['nullable', 'string', 'max:1000'],
            'collateral_value' => ['nullable', 'numeric', 'decimal:0,2', 'min:0'],
        ]);

        $borrower = Borrower::findOrFail($data['borrower_id']);
        abort_if(
            $borrower->risk_level === 'blacklisted',
            422,
            'This borrower is blacklisted. Clear their risk level in the borrower profile before granting a new loan.',
        );

        $product = LoanProduct::findOrFail($data['loan_product_id']);
        $productErrors = [];
        if (! $product->is_active) {
            $productErrors['loan_product_id'] = ['This loan product is inactive.'];
        }
        if ((float) $product->min_amount > 0 && (float) $data['principal'] < (float) $product->min_amount) {
            $productErrors['principal'] = [
                'Principal must be at least ₱'.number_format((float) $product->min_amount, 2).' for this product.',
            ];
        }
        if ((float) $product->max_amount > 0 && (float) $data['principal'] > (float) $product->max_amount) {
            $productErrors['principal'] = [
                'Principal must not exceed ₱'.number_format((float) $product->max_amount, 2).' for this product.',
            ];
        }
        if ($productErrors !== []) {
            throw ValidationException::withMessages($productErrors);
        }

        $plannedDisbursementDate = $data['planned_disbursement_date']
            ?? $data['disbursement_date']
            ?? null;
        $scheduleAnchor = Carbon::parse(
            $plannedDisbursementDate ?? now()->toDateString(),
        )->startOfDay();
        $repaymentFrequency = $this->repaymentSchedules->normalizeFrequency(
            $data['repayment_frequency'] ?? 'monthly',
        );
        $requestedFirstPaymentDate = isset($data['first_payment_date'])
            ? Carbon::parse($data['first_payment_date'])
            : null;
        $repaymentDay = $repaymentFrequency === 'monthly'
            ? ($data['repayment_day_of_month']
                ?? $requestedFirstPaymentDate?->day
                ?? $scheduleAnchor->day)
            : null;
        $firstPaymentDate = $this->repaymentSchedules->resolveFirstPaymentDate(
            $scheduleAnchor,
            $repaymentFrequency,
            $repaymentDay,
            $requestedFirstPaymentDate,
        );

        $interest = round(
            $product->interest_type === 'diminishing'
                ? $data['principal'] * ($product->interest_rate / 100 / 12)
                    * (($data['term_months'] + 1) / 2)
                : $data['principal'] * ($product->interest_rate / 100)
                    * ($data['term_months'] / 12),
            2,
        );

        $loan = DB::transaction(function () use ($data, $borrower, $product, $plannedDisbursementDate, $repaymentFrequency, $repaymentDay, $firstPaymentDate, $interest) {
            return Loan::create([
                'borrower_id' => $data['borrower_id'],
                'branch_id' => $borrower->branch_id,
                'loan_product_id' => $product->id,
                'loan_no' => app(DocumentNumberGenerator::class)
                    ->loanNumber((int) auth()->user()->organization_id),
                'principal' => $data['principal'],
                'interest_rate' => $product->interest_rate,
                'interest_type' => $product->interest_type,
                'penalty_rate' => $product->penalty_rate,
                'interest_amount' => $interest,
                'total_payable' => $data['principal'] + $interest,
                'outstanding_principal' => $data['principal'],
                'outstanding_interest' => $interest,
                'term_months' => $data['term_months'],
                'planned_disbursement_date' => $plannedDisbursementDate,
                'repayment_frequency' => $repaymentFrequency,
                'repayment_day_of_month' => $repaymentDay,
                'first_payment_date' => $firstPaymentDate->toDateString(),
                'status' => 'pending',
                'notes' => $data['notes'] ?? null,
                'comaker_name' => $data['comaker_name'] ?? null,
                'comaker_phone' => $data['comaker_phone'] ?? null,
                'comaker_relation' => $data['comaker_relation'] ?? null,
                'collateral_type' => $data['collateral_type'] ?? null,
                'collateral_description' => $data['collateral_description'] ?? null,
                'collateral_value' => $data['collateral_value'] ?? null,
            ]);
        });

        ActivityLog::record('loan.applied', 'loan', $loan->id);

        return response()->json(['data' => $loan->load('borrower', 'product')], 201);
    }

    public function approve(Request $request, Loan $loan)
    {
        $this->authorizePermission('loans.approve');
        $data = $request->validate([
            'disbursed_at' => [
                'nullable',
                'date_format:Y-m-d',
                'before_or_equal:today',
            ],
            'first_payment_date' => ['nullable', 'date_format:Y-m-d'],
        ]);

        return ['data' => $this->loans->approve(
            $loan,
            auth()->id(),
            $data['disbursed_at'] ?? null,
            $data['first_payment_date'] ?? null,
        )];
    }

    public function reject(Request $request, Loan $loan)
    {
        $this->authorizePermission('loans.approve');
        $data = $request->validate([
            'reason' => ['nullable', 'string', 'max:1000'],
        ]);

        $reason = $request->string('reason', '')->toString();
        $rejected = DB::transaction(function () use ($loan, $reason) {
            $lockedLoan = Loan::query()
                ->lockForUpdate()
                ->findOrFail($loan->id);
            abort_if($lockedLoan->status !== 'pending', 422, 'Loan is not pending.');

            $lockedLoan->update([
                'status' => 'rejected',
                'notes' => trim(($lockedLoan->notes ?? '')."\nRejected: ".$reason),
            ]);
            ActivityLog::record('loan.rejected', 'loan', $lockedLoan->id);

            return $lockedLoan->fresh();
        });

        return ['data' => $rejected];
    }

    public function schedule(Loan $loan)
    {
        $this->authorizePermission('loans.view');

        return ['data' => $loan->schedules()->orderBy('installment_no')->get()];
    }

    public function settle(Request $request, Loan $loan)
    {
        $this->authorizePermission('loans.settle');

        $data = $request->validate([
            'amount' => ['required', 'numeric', 'decimal:0,2', 'min:1'],
            'method' => ['nullable', 'in:cash,gcash,bank_transfer,qrph,check'],
            'idempotency_key' => ['nullable', 'string', 'max:100'],
        ]);

        return ['data' => $this->loans->settle(
            $loan,
            (float) $data['amount'],
            $data['method'] ?? 'cash',
            auth()->id(),
            $data['idempotency_key'] ?? null,
        )];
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

        return ['data' => app(WriteOffService::class)->writeOff(
            $loan, $data['reason'], auth()->id(),
        )];
    }

    public function promises(Loan $loan)
    {
        $this->authorizePermission('collections.view');

        return ['data' => $loan->promises()->with('creator')->latest()->get()];
    }

    public function storePromise(Request $request, Loan $loan)
    {
        $this->authorizePermission('collections.manage');

        $data = $request->validate([
            'promised_date' => ['required', 'date', 'after_or_equal:today'],
            'amount' => ['nullable', 'numeric', 'min:0'],
            'note' => ['nullable', 'string', 'max:500'],
        ]);

        $promise = PromiseToPay::create([
            'organization_id' => $loan->organization_id,
            'loan_id' => $loan->id,
            'borrower_id' => $loan->borrower_id,
            'promised_date' => $data['promised_date'],
            'amount' => $data['amount'] ?? null,
            'note' => $data['note'] ?? '',
            'status' => 'open',
            'created_by' => auth()->id(),
        ]);

        ActivityLog::record('promise.created', 'promise', $promise->id, [
            'loan_id' => $loan->id,
            'promised_date' => $data['promised_date'],
        ]);

        return response()->json(['data' => $promise], 201);
    }

    public function storeProduct(Request $request)
    {
        $this->authorizePermission('settings.manage');
        $this->requireUnrestrictedBranch($request, 'Loan product configuration');

        $data = $this->validatedProductData($request);
        $this->validateProductAmountRange($data);

        $product = LoanProduct::create([
            ...$data,
            'is_active' => $data['is_active'] ?? true,
        ]);

        ActivityLog::record('loan_product.created', 'loan_product', $product->id, [
            'name' => $product->name,
            'interest_rate' => $product->interest_rate,
            'term_months' => $product->term_months,
        ]);

        return response()->json(['data' => $product], 201);
    }

    public function updateProduct(Request $request, LoanProduct $loanProduct)
    {
        $this->authorizePermission('settings.manage');
        $this->requireUnrestrictedBranch($request, 'Loan product configuration');

        $data = $this->validatedProductData($request, updating: true);
        $merged = array_merge($loanProduct->only([
            'min_amount', 'max_amount',
        ]), $data);
        $this->validateProductAmountRange($merged);

        $before = $loanProduct->getAttributes();
        $loanProduct->update($data);

        ActivityLog::record('loan_product.updated', 'loan_product', $loanProduct->id, [
            'changes' => ActivityLog::diff($loanProduct, $before) ?: null,
        ]);

        return ['data' => $loanProduct->fresh()];
    }

    /**
     * @return array<string, mixed>
     */
    private function validatedProductData(Request $request, bool $updating = false): array
    {
        $required = $updating ? 'sometimes' : 'required';

        return $request->validate([
            'name' => [$required, 'string', 'max:120'],
            'description' => ['nullable', 'string', 'max:1000'],
            'interest_rate' => [$required, 'numeric', 'decimal:0,3', 'min:0', 'max:100'],
            'interest_type' => [$required, 'in:flat,diminishing'],
            'term_months' => [$required, 'integer', 'min:1', 'max:120'],
            'min_amount' => [$required, 'numeric', 'decimal:0,2', 'min:0'],
            'max_amount' => [$required, 'numeric', 'decimal:0,2', 'min:0'],
            'penalty_rate' => [$required, 'numeric', 'decimal:0,3', 'min:0', 'max:100'],
            'is_active' => ['sometimes', 'boolean'],
        ]);
    }

    /**
     * @param  array<string, mixed>  $data
     */
    private function validateProductAmountRange(array $data): void
    {
        $min = (float) ($data['min_amount'] ?? 0);
        $max = (float) ($data['max_amount'] ?? 0);
        if ($max > 0 && $max < $min) {
            throw ValidationException::withMessages([
                'max_amount' => ['Maximum amount must be zero (unlimited) or greater than the minimum amount.'],
            ]);
        }
    }

    public function products(Request $request)
    {
        $this->authorizePermission('loans.view');

        $includeInactive = $request->boolean('include_inactive')
            && $request->user()->hasPermission('settings.manage');

        return LoanProduct::when(
            ! $includeInactive,
            fn ($query) => $query->where('is_active', true),
        )
            ->orderBy('name')
            ->paginate($this->perPage($request, 50));
    }

    public function productDetail(LoanProduct $loanProduct)
    {
        $this->authorizePermission('loans.view');

        return ['data' => $loanProduct];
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
