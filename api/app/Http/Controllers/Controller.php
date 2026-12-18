<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;

abstract class Controller
{
    /**
     * Bounded pagination size shared by API list endpoints. Uncapped
     * client-supplied page sizes can otherwise turn one request into a
     * large database/memory load on shared hosting.
     */
    protected function perPage(Request $request, int $default = 20, int $maximum = 100): int
    {
        return min(max((int) $request->integer('per_page', $default), 1), $maximum);
    }

    /**
     * Organization-wide finance resources are not branch-partitioned.
     * Users assigned to a branch must not use them to infer other
     * branches' or investors' central financial position.
     */
    protected function requireUnrestrictedBranch(Request $request, string $resource): void
    {
        abort_unless(
            $request->user()->branchRestriction() === null,
            403,
            "{$resource} is only available to users without a branch restriction.",
        );
    }
}
