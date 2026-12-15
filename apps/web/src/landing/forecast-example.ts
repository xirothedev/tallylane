import type { Dictionary } from "./i18n";

type ExpenseId = keyof Dictionary["forecast"]["expenses"];

type ExpectedExpense =
  | { id: ExpenseId; status: "known" | "estimated"; amount: number }
  | { id: ExpenseId; status: "missing" };

export const forecastExpenses: readonly ExpectedExpense[] = [
  { id: "rent", status: "known", amount: 6_000_000 },
  { id: "tuition", status: "known", amount: 2_000_000 },
  { id: "electricity", status: "estimated", amount: 350_000 },
  { id: "water", status: "estimated", amount: 150_000 },
  { id: "parking", status: "missing" },
];

export function summarizeForecast(expenses: readonly ExpectedExpense[]) {
  const amounts = { known: 0, estimated: 0 };

  for (const expense of expenses) {
    if (expense.status !== "missing") {
      amounts[expense.status] += expense.amount;
    }
  }

  return { ...amounts, remaining: amounts.known + amounts.estimated };
}

const vnd = new Intl.NumberFormat("vi-VN", {
  style: "currency",
  currency: "VND",
});

export function formatVnd(amount: number) {
  return vnd.format(amount);
}
