<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\FinancialCategoryController;
use App\Http\Controllers\Api\FinancialEntryController;
use App\Http\Controllers\Api\FinancialSummaryController;
use App\Http\Middleware\EnsureGymAccess;
use Illuminate\Support\Facades\Route;

Route::prefix('auth')->group(function () {
    Route::post('/register', [AuthController::class, 'register'])->middleware('throttle:5,1');
    Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:5,1');

    Route::middleware('auth:sanctum')->group(function () {
        Route::get('/me', [AuthController::class, 'me']);
        Route::post('/logout', [AuthController::class, 'logout']);
    });
});

Route::middleware(['auth:sanctum', EnsureGymAccess::class])->prefix('gyms/{gym}')->group(function () {
    Route::get('/categories', [FinancialCategoryController::class, 'index']);
    Route::post('/categories', [FinancialCategoryController::class, 'store']);

    Route::get('/entries', [FinancialEntryController::class, 'index']);
    Route::post('/entries', [FinancialEntryController::class, 'store']);
    Route::get('/entries/{entry}', [FinancialEntryController::class, 'show']);
    Route::put('/entries/{entry}', [FinancialEntryController::class, 'update']);
    Route::delete('/entries/{entry}', [FinancialEntryController::class, 'void']);

    Route::get('/summary', FinancialSummaryController::class);
});
