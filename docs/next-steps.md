# GymBabe next steps

## Current scope

GymBabe is an admin bookkeeping app. It records income and expenses and summarizes results. It does not manage attendance, member accounts, subscription renewals, or product stock.

Membership payments are income entries. Product sales can include item details to calculate gross margin. Financial entries are scoped to a gym and accessed through the Laravel API.

## Financial definitions

- **Cash net**: posted income minus posted expenses for the selected period.
- **Product gross profit**: quantity × (sale price − cost), summed over itemized product sales.
- **Estimated profit**: income without item details + product gross profit − expenses.

Itemized product-sale revenue is replaced by its gross margin when estimating profit so revenue is not counted twice. Product sales in a margin-tracking category require item details.

## Remaining work

1. Select MySQL or PostgreSQL and configure the Laravel environment.
2. Run the Laravel migrations against that database and create an initial admin account.
3. Connect Flutter login, category list, financial entry form, history, and dashboard to the API.
4. Replace product-stock fields in the Flutter form with income/expense fields; keep optional item details for product margins.
5. Decide dashboard date filters and whether admin accounts need multiple gym locations.
6. Add Excel import after the manual bookkeeping flow is connected.
