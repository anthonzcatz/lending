<?php

/*
|--------------------------------------------------------------------------
| Neutralize machine-global env injection
|--------------------------------------------------------------------------
|
| This development machine has a php.ini `auto_prepend_file`
| (C:\xampp\config\cstdc_env_setup.php, belonging to the unrelated CSTDC
| project) that force-injects generic DB_HOST/DB_PORT/etc. variables into
| every PHP process. Because Laravel's immutable dotenv never overrides
| pre-existing real env vars, those injected values would silently beat
| this project's .env — pointing artisan/serve at a remote production
| MySQL server. Unset them before the framework boots so .env is the
| single source of truth. The production server does not have this
| prepend file, so this is a no-op there.
|
*/

foreach (['DB_HOST', 'DB_PORT', 'DB_USER', 'DB_PASS', 'DB_NAME'] as $injected) {
    putenv($injected);
}
