<?php

namespace Tests\Feature;

use App\Models\BorrowerDocument;
use App\Models\Branch;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class BorrowerDocumentTest extends TestCase
{
    use RefreshDatabase;

    public function test_borrower_document_can_be_uploaded_and_downloaded_from_private_storage(): void
    {
        Storage::fake('local');
        Storage::fake('public');
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        Sanctum::actingAs($user);

        $response = $this->post(
            "/api/v1/borrowers/{$borrower->id}/documents",
            [
                'file' => UploadedFile::fake()->createWithContent(
                    'agreement.pdf',
                    "%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF",
                ),
                'type' => 'contract',
            ],
        );
        $response->assertCreated()
            ->assertJsonPath('data.name', 'agreement.pdf')
            ->assertJsonPath('data.type', 'contract');

        $document = BorrowerDocument::query()->firstOrFail();
        Storage::disk('local')->assertExists($document->path);
        $this->assertFalse(Storage::disk('public')->exists($document->path));

        $this->get("/api/v1/documents/{$document->id}/download")
            ->assertOk()
            ->assertDownload('agreement.pdf');
    }

    public function test_upload_rejects_files_outside_the_supported_document_types(): void
    {
        $organization = $this->makeOrganization();
        $user = $this->makeUser($organization);
        $borrower = $this->makeBorrower($organization);
        Sanctum::actingAs($user);

        $this->post("/api/v1/borrowers/{$borrower->id}/documents", [
            'file' => UploadedFile::fake()->create(
                'payload.exe',
                10,
                'application/x-msdownload',
            ),
            'type' => 'document',
        ])->assertUnprocessable();

        $this->assertDatabaseCount('borrower_documents', 0);
    }

    public function test_document_download_is_scoped_to_the_authenticated_organization(): void
    {
        Storage::fake('local');
        $organization = $this->makeOrganization();
        $borrower = $this->makeBorrower($organization);
        $path = "org/{$organization->id}/borrowers/{$borrower->id}/identity.pdf";
        Storage::disk('local')->put($path, 'private test document');
        $document = BorrowerDocument::create([
            'borrower_id' => $borrower->id,
            'name' => 'identity.pdf',
            'type' => 'valid_id',
            'path' => $path,
            'size_bytes' => 21,
        ]);

        $otherOrganization = $this->makeOrganization('Other Lending');
        Sanctum::actingAs($this->makeUser($otherOrganization));

        $this->get("/api/v1/documents/{$document->id}/download")
            ->assertNotFound();
    }

    public function test_document_download_is_scoped_to_the_users_branch(): void
    {
        Storage::fake('local');
        $organization = $this->makeOrganization();
        $branchA = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch A',
            'is_main' => true,
        ]);
        $branchB = Branch::withoutGlobalScopes()->create([
            'organization_id' => $organization->id,
            'name' => 'Branch B',
            'is_main' => false,
        ]);
        $borrower = $this->makeBorrower($organization);
        $borrower->update(['branch_id' => $branchA->id]);
        $path = "org/{$organization->id}/borrowers/{$borrower->id}/identity.pdf";
        Storage::disk('local')->put($path, 'private test document');
        $document = BorrowerDocument::create([
            'borrower_id' => $borrower->id,
            'name' => 'identity.pdf',
            'type' => 'valid_id',
            'path' => $path,
            'size_bytes' => 21,
        ]);

        $collector = $this->makeUser($organization, 'collector');
        $collector->update(['branch_id' => $branchB->id]);
        Sanctum::actingAs($collector);

        $this->get("/api/v1/documents/{$document->id}/download")
            ->assertNotFound();
    }
}
