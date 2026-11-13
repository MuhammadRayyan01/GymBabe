<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('gyms', function (Blueprint $table) {
            $table->id();
            $table->string('name');
            $table->string('timezone')->default('Asia/Jakarta');
            $table->timestamps();
        });

        Schema::create('gym_admins', function (Blueprint $table) {
            $table->foreignId('gym_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('role')->default('owner');
            $table->timestamps();
            $table->primary(['gym_id', 'user_id']);
        });

        Schema::create('financial_categories', function (Blueprint $table) {
            $table->id();
            $table->foreignId('gym_id')->constrained()->cascadeOnDelete();
            $table->enum('direction', ['income', 'expense']);
            $table->string('name');
            $table->boolean('tracks_margin')->default(false);
            $table->boolean('is_active')->default(true);
            $table->timestamps();
            $table->unique(['gym_id', 'direction', 'name']);
            $table->unique(['gym_id', 'id', 'direction']);
        });

        Schema::create('financial_entries', function (Blueprint $table) {
            $table->id();
            $table->foreignId('gym_id')->constrained()->cascadeOnDelete();
            $table->unsignedBigInteger('category_id');
            $table->enum('direction', ['income', 'expense']);
            $table->unsignedBigInteger('amount');
            $table->timestamp('occurred_at');
            $table->enum('payment_method', ['cash', 'transfer', 'card', 'other'])->default('cash');
            $table->text('description');
            $table->string('reference')->nullable();
            $table->enum('status', ['posted', 'voided'])->default('posted');
            $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();
            $table->unique(['gym_id', 'id']);
            $table->foreign(['gym_id', 'category_id', 'direction'])
                ->references(['gym_id', 'id', 'direction'])
                ->on('financial_categories');
            $table->index(['gym_id', 'occurred_at', 'status']);
            $table->index(['gym_id', 'direction', 'occurred_at', 'status']);
        });

        Schema::create('financial_entry_items', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('gym_id');
            $table->unsignedBigInteger('entry_id');
            $table->string('item_name');
            $table->string('sku')->nullable();
            $table->decimal('quantity', 12, 3);
            $table->unsignedBigInteger('unit_revenue');
            $table->unsignedBigInteger('unit_cost');
            $table->timestamps();
            $table->foreign(['gym_id', 'entry_id'])
                ->references(['gym_id', 'id'])
                ->on('financial_entries')
                ->cascadeOnDelete();
            $table->index(['gym_id', 'entry_id']);
        });

        Schema::create('personal_access_tokens', function (Blueprint $table) {
            $table->id();
            $table->morphs('tokenable');
            $table->text('name');
            $table->string('token', 64)->unique();
            $table->text('abilities')->nullable();
            $table->timestamp('last_used_at')->nullable();
            $table->timestamp('expires_at')->nullable()->index();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('personal_access_tokens');
        Schema::dropIfExists('financial_entry_items');
        Schema::dropIfExists('financial_entries');
        Schema::dropIfExists('financial_categories');
        Schema::dropIfExists('gym_admins');
        Schema::dropIfExists('gyms');
    }
};
