# GymBabe API

Laravel API for gym income and expense bookkeeping. Flutter uses Sanctum bearer tokens.

## Setup

1. Install PHP 8.3 or newer, Composer, and a database server with its PHP PDO driver.
2. Copy `.env.example` to `.env` and set the database connection and credentials.
3. Run `composer install`, `php artisan key:generate`, and `php artisan migrate`.
4. Start the API with `php artisan serve`.

The migration supports MySQL and PostgreSQL. Select one in `.env` before migrating.

## Routes

| Method | Path | Purpose |
| --- | --- | --- |
| POST | `/api/auth/register` | Create gym owner, gym, default categories, and token |
| POST | `/api/auth/login` | Sign in and issue a token |
| GET | `/api/auth/me` | Return signed-in user and gyms |
| POST | `/api/auth/logout` | Revoke current token |
| GET, POST | `/api/gyms/{gym}/categories` | List or add financial categories |
| GET, POST | `/api/gyms/{gym}/entries` | List or record financial entries |
| GET, PUT, DELETE | `/api/gyms/{gym}/entries/{entry}` | Read, replace, or void an entry |
| GET | `/api/gyms/{gym}/summary` | Summarize a date range |

Send `Authorization: Bearer <token>` to protected routes. Entry amounts use whole rupiah. Product sale entries can include item lines with `item_name`, `quantity`, `unit_revenue`, and `unit_cost`; their line revenue must equal the entry amount.

The registration route is open for initial development. Restrict account creation before public deployment. Dashboard profit is estimated from non-itemized income, itemized product margins, and expenses; it is not a full accounting ledger.
