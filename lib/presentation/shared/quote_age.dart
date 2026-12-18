const exchangeRateStaleDays = 30;
const exchangeRateStaleMs = exchangeRateStaleDays * 24 * 60 * 60 * 1000;

bool isStaleRate(int quotedAt, int nowMs) =>
    nowMs > quotedAt && nowMs - quotedAt > exchangeRateStaleMs;

bool isFutureRate(int quotedAt, int nowMs) => quotedAt > nowMs;
