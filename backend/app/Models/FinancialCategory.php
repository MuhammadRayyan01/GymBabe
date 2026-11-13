<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class FinancialCategory extends Model
{
    protected $fillable = ['direction', 'name', 'tracks_margin', 'is_active'];

    protected function casts(): array
    {
        return ['tracks_margin' => 'boolean', 'is_active' => 'boolean'];
    }

    public function gym(): BelongsTo
    {
        return $this->belongsTo(Gym::class);
    }

    public function entries(): HasMany
    {
        return $this->hasMany(FinancialEntry::class, 'category_id');
    }
}
