<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class FinancialEntryItem extends Model
{
    protected $fillable = ['gym_id', 'item_name', 'sku', 'quantity', 'unit_revenue', 'unit_cost'];

    protected function casts(): array
    {
        return [
            'quantity' => 'decimal:3',
            'unit_revenue' => 'integer',
            'unit_cost' => 'integer',
        ];
    }

    public function entry(): BelongsTo
    {
        return $this->belongsTo(FinancialEntry::class, 'entry_id');
    }
}
