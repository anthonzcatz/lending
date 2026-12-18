<?php

namespace App\Providers;

use App\Models\Account;
use App\Models\BankAccount;
use App\Models\Borrower;
use App\Models\BorrowerDocument;
use App\Models\Branch;
use App\Models\CapitalTransaction;
use App\Models\Expense;
use App\Models\Investor;
use App\Models\JournalEntry;
use App\Models\Loan;
use App\Models\LoanProduct;
use App\Models\LoanSchedule;
use App\Models\Organization;
use App\Models\Payment;
use App\Models\ProfitDistribution;
use App\Models\PromiseToPay;
use App\Models\User;
use App\Services\SyncRevision;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        $this->registerSyncRevisionHooks();
    }

    /**
     * Keep the organization's sync revision monotonic whenever shared
     * operational data changes. Child rows without their own tenant key
     * resolve the parent id explicitly so raw global-scope bypasses in
     * console jobs still publish to the correct organization.
     */
    private function registerSyncRevisionHooks(): void
    {
        $tenantModels = [
            Account::class,
            BankAccount::class,
            Borrower::class,
            Branch::class,
            CapitalTransaction::class,
            Expense::class,
            Investor::class,
            JournalEntry::class,
            Loan::class,
            LoanProduct::class,
            Payment::class,
            ProfitDistribution::class,
            PromiseToPay::class,
            User::class,
        ];

        foreach ($tenantModels as $modelClass) {
            $modelClass::saved(
                fn ($model) => SyncRevision::bump((int) $model->organization_id),
            );
            $modelClass::deleted(
                fn ($model) => SyncRevision::bump((int) $model->organization_id),
            );
        }

        Organization::saved(
            fn (Organization $organization) => SyncRevision::bump((int) $organization->id),
        );

        LoanSchedule::saved(function (LoanSchedule $schedule): void {
            SyncRevision::bump((int) DB::table('loans')
                ->where('id', $schedule->loan_id)
                ->value('organization_id'));
        });
        LoanSchedule::deleted(function (LoanSchedule $schedule): void {
            SyncRevision::bump((int) DB::table('loans')
                ->where('id', $schedule->loan_id)
                ->value('organization_id'));
        });
        BorrowerDocument::saved(function (BorrowerDocument $document): void {
            SyncRevision::bump((int) DB::table('borrowers')
                ->where('id', $document->borrower_id)
                ->value('organization_id'));
        });
        BorrowerDocument::deleted(function (BorrowerDocument $document): void {
            SyncRevision::bump((int) DB::table('borrowers')
                ->where('id', $document->borrower_id)
                ->value('organization_id'));
        });
    }
}
