<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\FinancialCategory;
use App\Models\FinancialEntry;
use App\Models\Gym;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Database\Query\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class FinancialEntryController extends Controller
{
    public function index(Request $request, Gym $gym): JsonResponse
    {
        $filters = $request->validate([
            'from' => ['nullable', 'date'],
            'to' => ['nullable', 'date', 'after_or_equal:from'],
            'direction' => ['nullable', 'in:income,expense'],
            'category_id' => ['nullable', 'integer'],
            'per_page' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        $query = $gym->entries()->with(['category', 'items'])->where('status', 'posted');

        if (isset($filters['from'])) {
            $query->whereDate('occurred_at', '>=', $filters['from']);
        }

        if (isset($filters['to'])) {
            $query->whereDate('occurred_at', '<=', $filters['to']);
        }

        if (isset($filters['direction'])) {
            $query->where('direction', $filters['direction']);
        }

        if (isset($filters['category_id'])) {
            $query->where('category_id', $filters['category_id']);
        }

        return response()->json($query->orderByDesc('occurred_at')->paginate($filters['per_page'] ?? 20));
    }

    public function show(Gym $gym, string $entry): JsonResponse
    {
        return response()->json($this->findEntry($gym, $entry)->load(['category', 'items']));
    }

    public function store(Request $request, Gym $gym): JsonResponse
    {
        $data = $this->validatedEntry($request, $gym);
        $items = array_map(fn (array $item) => $item + ['gym_id' => $gym->id], $data['items'] ?? []);
        unset($data['items']);

        $entry = DB::transaction(function () use ($gym, $request, $data, $items) {
            $entry = $gym->entries()->create($data + ['created_by' => $request->user()->id]);
            $entry->items()->createMany($items);

            return $entry;
        });

        return response()->json($entry->load(['category', 'items']), 201);
    }

    public function update(Request $request, Gym $gym, string $entry): JsonResponse
    {
        $record = $this->findEntry($gym, $entry);

        abort_if($record->status === 'voided', 409, 'Catatan yang dibatalkan tidak dapat diubah.');

        $data = $this->validatedEntry($request, $gym);
        $items = array_map(fn (array $item) => $item + ['gym_id' => $gym->id], $data['items'] ?? []);
        unset($data['items']);

        DB::transaction(function () use ($record, $data, $items) {
            $record->update($data);
            $record->items()->delete();
            $record->items()->createMany($items);
        });

        return response()->json($record->refresh()->load(['category', 'items']));
    }

    public function void(Gym $gym, string $entry): JsonResponse
    {
        $record = $this->findEntry($gym, $entry);
        $record->update(['status' => 'voided']);

        return response()->json(['message' => 'Catatan dibatalkan.']);
    }

    private function findEntry(Gym $gym, string $entry): FinancialEntry
    {
        return $gym->entries()->with(['category', 'items'])->findOrFail($entry);
    }

    private function validatedEntry(Request $request, Gym $gym): array
    {
        $data = $request->validate([
            'direction' => ['required', 'in:income,expense'],
            'category_id' => [
                'required',
                'integer',
                Rule::exists('financial_categories', 'id')->where(
                    fn (Builder $query) => $query->where('gym_id', $gym->id)
                        ->where('direction', $request->input('direction'))
                        ->where('is_active', true)
                ),
            ],
            'amount' => ['required', 'integer', 'min:1'],
            'occurred_at' => ['required', 'date'],
            'payment_method' => ['required', 'in:cash,transfer,card,other'],
            'description' => ['required', 'string', 'max:5000'],
            'reference' => ['nullable', 'string', 'max:255'],
            'items' => ['sometimes', 'array', 'max:100'],
            'items.*.item_name' => ['required', 'string', 'max:255'],
            'items.*.sku' => ['nullable', 'string', 'max:100'],
            'items.*.quantity' => ['required', 'numeric', 'gt:0'],
            'items.*.unit_revenue' => ['required', 'integer', 'min:0'],
            'items.*.unit_cost' => ['required', 'integer', 'min:0'],
        ]);

        $category = FinancialCategory::where('gym_id', $gym->id)->findOrFail($data['category_id']);
        $items = $data['items'] ?? [];

        if ($category->tracks_margin && $items === []) {
            throw ValidationException::withMessages(['items' => ['Rincian barang wajib untuk kategori ini.']]);
        }

        if ($items !== [] && $data['direction'] !== 'income') {
            throw ValidationException::withMessages(['items' => ['Rincian barang hanya dapat ditambahkan pada pemasukan.']]);
        }

        if ($items !== []) {
            $itemRevenue = array_sum(array_map(
                fn (array $item) => (int) round((float) $item['quantity'] * $item['unit_revenue']),
                $items
            ));

            if ($itemRevenue !== (int) $data['amount']) {
                throw ValidationException::withMessages(['amount' => ['Jumlah harus sama dengan total rincian barang.']]);
            }
        }

        return $data;
    }
}
