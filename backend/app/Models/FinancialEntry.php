<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class FinancialEntry extends Model
{
    protected $fillable = [
        'category_id', 'direction', 'amount', 'occurred_at', 'payment_method',
        'description', 'reference', 'status', 'created_by',
    ];

    protected function casts(): array
    {
        return ['amount' => 'integer', 'occurred_at' => 'datetime'];
    }

    public function gym(): BelongsTo
    {
        return $this->belongsTo(Gym::class);
    }

    public function category(): BelongsTo
    {
        return $this->belongsTo(FinancialCategory::class, 'category_id');
    }

    public function items(): HasMany
    {
        return $this->hasMany(FinancialEntryItem::class, 'entry_id');
    }
}
