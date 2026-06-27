# Lago AI Scalper — TradingView Indicator

An adaptive, multi-factor scalping indicator written in **Pine Script v6** for
TradingView. Works on **all markets** — Forex, Crypto, Indices, Stocks,
Commodities — because every feature is normalized by ATR (volatility), so it
adjusts automatically to each instrument's price scale.

> File: [`LagoAI_Scalper.pine`](./LagoAI_Scalper.pine)

## How the "AI" works (honest explanation)

TradingView's Pine Script **cannot run a trained neural network** — there is no
way to load model weights or run inference on a chart. So instead of pretending,
this indicator implements a real, transparent **machine-learning-style scoring
engine** that you *can* run in Pine:

1. **Feature engineering** — 7 features: EMA trend, momentum, RSI, Stochastic,
   MACD histogram, volume/volatility, and a higher-timeframe trend filter.
2. **Normalization** — each feature is mapped to a comparable `-1..+1` scale,
   ATR-normalized so it behaves the same on EURUSD or BTCUSD.
3. **Weighted linear model** — features are multiplied by tunable weights and
   summed into a single score (the "logit"). The weights *are* the model and are
   fully adjustable in the settings.
4. **Sigmoid activation** — the logit is squashed into a probability `0..100%`
   (this is exactly the math behind logistic regression).
5. **Adaptive gating** — signals only fire when confidence clears a threshold
   that **rises automatically in high-volatility regimes** to avoid noise.

This is a deterministic, fully inspectable model — not a black box. You can tune
every weight to match your style or a market you've backtested.

## Signals

- **BUY / SELL labels** print when model confidence exceeds the (adaptive)
  threshold and the directional bias flips.
- **ATR-based SL / TP** labels are drawn for each signal.
- **Dashboard** (top-right) shows live bias, confidence, threshold, volatility
  regime, and HTF trend.
- **Alerts**: both `alertcondition` (for TradingView's alert dialog) and
  `alert()` (for instant push/webhook) are included.

## Install on TradingView (step by step)

1. Open [tradingview.com](https://www.tradingview.com) and load any chart.
2. Open the **Pine Editor** (bottom panel → "Pine Editor" tab).
3. Delete the template code, then paste the full contents of
   `LagoAI_Scalper.pine`.
4. Click **Save** (name it "Lago AI Scalper"), then **Add to chart**.
5. Click the indicator's **⚙ settings** to tune weights, periods, confidence
   threshold, and ATR risk multipliers.

### Setting up alerts

1. Click the **Alarm clock (Alerts)** icon → **Create Alert**.
2. Condition: **Lago AI Scalper** → choose `Lago AI BUY` or `Lago AI SELL`.
3. Set notification (popup, app push, email, or **Webhook URL** to forward to a
   broker/bot). Click **Create**.

## Recommended starting settings for scalping

| Setting | Forex / Indices | Crypto |
|---|---|---|
| Chart timeframe | 1m – 5m | 1m – 15m |
| Higher Timeframe | 15m | 1h |
| Min Confidence | 65% | 70% |
| Adaptive Threshold | On | On |
| SL (x ATR) | 1.2 | 1.5 |
| TP (x ATR) | 1.8 | 2.5 |

## Important notes

- **Tuning required.** The default weights are sensible but *not* optimized for
  your specific symbol. Use TradingView's bar-replay / visual backtest and
  adjust weights and the confidence threshold before risking capital.
- **No repaint on closed bars.** Signals are confirmed using bar-close logic and
  `lookahead_off` on the higher-timeframe request, and alerts use
  `once_per_bar_close`.
- **Not financial advice.** Scalping is high-frequency and high-risk. Always use
  a stop loss and position sizing you can afford to lose.

## Relationship to the MT5 bot

This repo also contains the MetaTrader 5 bot (`LagoTradingBot.mq5`). The Pine
indicator is a separate, chart-side tool for TradingView. To act on its signals
automatically you can connect TradingView alert **webhooks** to your execution
layer (e.g. a broker API or bridge).
