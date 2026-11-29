<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Gym;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class AuthController extends Controller
{
    public function auto(Request $request): JsonResponse
    {
        $data = $request->validate([
            'device_name' => ['nullable', 'string', 'max:100'],
        ]);

        [$user, $gym] = DB::transaction(function () {
            $gym = Gym::orderBy('id')->first();
            $user = $gym?->admins()->orderBy('users.id')->first() ?? User::orderBy('id')->first();

            if (! $user) {
                $user = User::create([
                    'name' => 'Owner GymBabe',
                    'email' => 'owner@gymbabe.local',
                    'password' => Str::random(32),
                ]);
            }

            if (! $gym) {
                $gym = Gym::create(['name' => (string) env('DEFAULT_GYM_NAME', 'GymBabe')]);
            }

            if (! $gym->admins()->whereKey($user->id)->exists()) {
                $gym->admins()->attach($user->id, ['role' => 'owner']);
            }

            if ($gym->categories()->count() === 0) {
                foreach ($this->defaultCategories() as [$direction, $name, $tracksMargin]) {
                    $gym->categories()->create([
                        'direction' => $direction,
                        'name' => $name,
                        'tracks_margin' => $tracksMargin,
                    ]);
                }
            }

            return [$user, $gym];
        });

        return response()->json($this->tokenResponse($user, $gym, $data['device_name'] ?? 'GymBabe Client'));
    }

    public function register(Request $request): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', 'min:8'],
            'gym_name' => ['required', 'string', 'max:255'],
            'device_name' => ['nullable', 'string', 'max:100'],
        ]);

        [$user, $gym] = DB::transaction(function () use ($data) {
            $user = User::create([
                'name' => $data['name'],
                'email' => $data['email'],
                'password' => $data['password'],
            ]);

            $gym = Gym::create(['name' => $data['gym_name']]);
            $gym->admins()->attach($user->id, ['role' => 'owner']);

            foreach ($this->defaultCategories() as [$direction, $name, $tracksMargin]) {
                $gym->categories()->create([
                    'direction' => $direction,
                    'name' => $name,
                    'tracks_margin' => $tracksMargin,
                ]);
            }

            return [$user, $gym];
        });

        return response()->json($this->tokenResponse($user, $gym, $data['device_name'] ?? 'mobile'), 201);
    }

    public function login(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
            'device_name' => ['nullable', 'string', 'max:100'],
        ]);

        $user = User::where('email', $data['email'])->first();

        if (! $user || ! Hash::check($data['password'], $user->password)) {
            throw ValidationException::withMessages(['email' => ['Email atau kata sandi salah.']]);
        }

        $gym = $user->gyms()->first();

        if (! $gym) {
            throw ValidationException::withMessages(['email' => ['Akun belum terhubung ke gym.']]);
        }

        return response()->json($this->tokenResponse($user, $gym, $data['device_name'] ?? 'mobile'));
    }

    public function me(Request $request): JsonResponse
    {
        return response()->json([
            'user' => $request->user()->only(['id', 'name', 'email']),
            'gyms' => $request->user()->gyms()->select('gyms.id', 'gyms.name')->get(),
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return response()->json(['message' => 'Berhasil keluar.']);
    }

    private function tokenResponse(User $user, Gym $gym, string $device): array
    {
        return [
            'token' => $user->createToken($device)->plainTextToken,
            'user' => $user->only(['id', 'name', 'email']),
            'gym' => $gym->only(['id', 'name']),
        ];
    }

    private function defaultCategories(): array
    {
        return [
            ['income', 'Membership', false],
            ['income', 'Penjualan Barang', true],
            ['income', 'Pemasukan Lain', false],
            ['expense', 'Sewa', false],
            ['expense', 'Gaji', false],
            ['expense', 'Utilitas', false],
            ['expense', 'Peralatan', false],
            ['expense', 'Persediaan', false],
            ['expense', 'Pemasaran', false],
            ['expense', 'Pengeluaran Lain', false],
        ];
    }
}
