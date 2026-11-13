<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Gym;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

class FinancialSummaryController extends Controller
{
    public function __invoke(Request $request, Gym $gym): JsonResponse
    {
        $filters = $request->validate([
            'from' => ['nullable', 'date'],
            'to' => ['nullable', 'date', 'after_or_equal:from'],
        ]);

        $from = Carbon::parse($filters['from'] ?? now()->startOfMonth())->startOfDay();
        $to = Carbon::parse($filters['to'] ?? now())->endOfDay();
        $entries = $gym->entries()->where('status', 'posted')->whereBetween('occurred_at', [$from, $to]);

        $income = (int) (clone $entries)->where('direction', 'income')->sum('amount');
        $expenses = (int) (clone $entries)->where('direction', 'expense')->sum('amount');
        $incomeWithoutItems = (int) (clone $entries)
            ->where('direction', 'income')
            ->whereDoesntHave('items')
            ->sum('amount');

        $grossProfit = (int) round((float) DB::table('financial_entry_items as items')
            ->join('financial_entries as entries', 'entries.id', '=', 'items.entry_id')
            ->where('items.gym_id', $gym->id)
            ->where('entries.gym_id', $gym->id)
            ->where('entries.direction', 'income')
            ->where('entries.status', 'posted')
            ->whereBetween('entries.occurred_at', [$from, $to])
            ->sum(DB::raw('items.quantity * (items.unit_revenue - items.unit_cost)')));

        $incomeByCategory = (clone $entries)
            ->where('direction', 'income')
            ->select('category_id', DB::raw('SUM(amount) as amount'), DB::raw('COUNT(*) as entries_count'))
            ->groupBy('category_id')
            ->with('category:id,name,direction,tracks_margin')
            ->get();

        $expenseByCategory = (clone $entries)
            ->where('direction', 'expense')
            ->select('category_id', DB::raw('SUM(amount) as amount'), DB::raw('COUNT(*) as entries_count'))
            ->groupBy('category_id')
            ->with('category:id,name,direction,tracks_margin')
            ->get();

        return response()->json([
            'period' => ['from' => $from->toDateString(), 'to' => $to->toDateString()],
            'total_income' => $income,
            'total_expenses' => $expenses,
            'cash_net' => $income - $expenses,
            'product_gross_profit' => $grossProfit,
            'estimated_profit' => $incomeWithoutItems + $grossProfit - $expenses,
            'income_by_category' => $incomeByCategory,
            'expenses_by_category' => $expenseByCategory,
        ]);
    }
}
