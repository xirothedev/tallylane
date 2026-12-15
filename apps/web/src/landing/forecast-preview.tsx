import { ForecastAmount } from "./forecast-amount";
import { formatVnd, forecastExpenses, summarizeForecast } from "./forecast-example";
import type { Dictionary } from "./i18n";

export function ForecastPreview({ dict }: { dict: Dictionary }) {
  const { forecast, suggestion } = dict;
  const totals = summarizeForecast(forecastExpenses);

  return (
    <section id="du-bao-mau" className="forecast" aria-labelledby="forecast-title" tabIndex={-1}>
      <div className="forecast-sheet" data-scroll-reveal>
        <div className="forecast-toolbar">
          <h2 id="forecast-title">{forecast.title}</h2>
          <span>{forecast.exampleLabel}</span>
        </div>

        <div className="forecast-grid">
          <div className="forecast-summary">
            <p className="forecast-horizon">
              <span aria-hidden="true" className="period-mark" />
              {forecast.horizon}
            </p>
            <dl className="forecast-total">
              <dt>{forecast.total}</dt>
              <dd>
                <ForecastAmount amount={totals.remaining} />
              </dd>
            </dl>
            <div className="forecast-meter" aria-hidden="true">
              <span style={{ flexGrow: totals.known }} />
              <span style={{ flexGrow: totals.estimated }} />
            </div>
            <dl className="forecast-legend">
              <div>
                <dt>{forecast.statuses.known}</dt>
                <dd>{formatVnd(totals.known)}</dd>
              </div>
              <div>
                <dt>{forecast.statuses.estimated}</dt>
                <dd>{formatVnd(totals.estimated)}</dd>
              </div>
            </dl>
          </div>

          <div className="forecast-breakdown">
            <h3>{forecast.breakdown}</h3>
            {/* oxlint-disable-next-line jsx-a11y/no-redundant-roles -- Safari omits list semantics when markers are removed. */}
            <ul className="expense-list" role="list">
              {forecastExpenses.map((expense) => (
                <li className="expense" key={expense.id}>
                  <span className={`expense-mark ${expense.status}`} aria-hidden="true" />
                  <span className="expense-label">
                    <span>{forecast.expenses[expense.id].label}</span>
                    <span className={`expense-status ${expense.status}`}>
                      {forecast.statuses[expense.status]}
                    </span>
                  </span>
                  {expense.status !== "missing" && (
                    <span className="expense-amount">{formatVnd(expense.amount)}</span>
                  )}
                </li>
              ))}
            </ul>
          </div>
          <details className="disclosure sources">
            <summary>{forecast.sources}</summary>
            <div className="sources-panel">
              <dl>
                {forecastExpenses.map(({ id }) => (
                  <div key={id}>
                    <dt>{forecast.expenses[id].label}</dt>
                    <dd>{forecast.expenses[id].source}</dd>
                  </div>
                ))}
              </dl>
              <p>{forecast.missingNote}</p>
            </div>
          </details>
        </div>
      </div>

      <aside className="suggestion" aria-labelledby="suggestion-title" data-scroll-reveal>
        <div className="suggestion-kicker">
          <span aria-hidden="true" className="suggestion-mark">
            ✦
          </span>
          {suggestion.label}
        </div>
        <div>
          <h3 id="suggestion-title">{suggestion.title}</h3>
          <p>{suggestion.description(formatVnd(totals.known))}</p>
        </div>
      </aside>
    </section>
  );
}
