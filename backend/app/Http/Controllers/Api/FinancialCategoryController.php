<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Gym;
use Illuminate\Database\Query\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class FinancialCategoryController extends Controller
{
    public function index(Gym $gym): JsonResponse
    {
        return response()->json($gym->categories()->where('is_active', true)->orderBy('direction')->orderBy('name')->get());
    }

    public function store(Request $request, Gym $gym): JsonResponse
    {
        $data = $request->validate([
            'direction' => ['required', 'in:income,expense'],
            'name' => [
                'required', 'string', 'max:255',
                Rule::unique('financial_categories', 'name')->where(
                    fn (Builder $query) => $query->where('gym_id', $gym->id)
                        ->where('direction', $request->input('direction'))
                ),
            ],
            'tracks_margin' => ['sometimes', 'boolean'],
        ]);

        if ($data['direction'] === 'expense' && ($data['tracks_margin'] ?? false)) {
            return response()->json(['message' => 'Kategori pengeluaran tidak dapat melacak margin.'], 422);
        }

        $category = $gym->categories()->create($data);

        return response()->json($category, 201);
    }
}
