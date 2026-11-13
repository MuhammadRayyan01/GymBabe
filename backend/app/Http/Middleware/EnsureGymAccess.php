<?php

namespace App\Http\Middleware;

use App\Models\Gym;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureGymAccess
{
    public function handle(Request $request, Closure $next): Response
    {
        $gym = $request->route('gym');
        $gymId = $gym instanceof Gym ? $gym->getKey() : $gym;
        $hasAccess = $request->user()
            ->gyms()
            ->whereKey($gymId)
            ->exists();

        abort_unless($hasAccess, 403);

        return $next($request);
    }
}
