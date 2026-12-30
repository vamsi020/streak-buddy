/**
 * UTC ISO-week key helpers matching PostgreSQL `to_char(ts AT TIME ZONE 'UTC',
 * 'IYYY-"W"IW')` across year boundaries (e.g. 2026-12-30 -> `2026-W53`).
 */

const ISO_WEEK_KEY_RE = /^(\d{4})-W(\d{2})$/;

function isoWeeksInYear(isoYear: number): number {
  // Dec 28 is always in the last ISO week of its ISO year.
  const dec28 = new Date(Date.UTC(isoYear, 11, 28));
  const dayOfYear =
    Math.floor(
      (dec28.getTime() - Date.UTC(isoYear, 0, 1)) / 86_400_000,
    ) + 1;
  const weekdayMondayFirst = dec28.getUTCDay() || 7;
  return Math.floor((dayOfYear - weekdayMondayFirst + 10) / 7);
}

/**
 * Formats a date's UTC calendar day as an ISO week key `YYYY-Www` with a
 * zero-padded week number (`W01..W53`).
 */
export function formatUtcIsoWeekKey(input: Date): string {
  const date = new Date(
    Date.UTC(
      input.getUTCFullYear(),
      input.getUTCMonth(),
      input.getUTCDate(),
    ),
  );
  const weekdayMondayFirst = date.getUTCDay() || 7;
  // Thursday of the same ISO week determines the ISO year.
  date.setUTCDate(date.getUTCDate() + 4 - weekdayMondayFirst);
  const isoYear = date.getUTCFullYear();
  const yearStart = Date.UTC(isoYear, 0, 1);
  const week = Math.ceil(
    ((date.getTime() - yearStart) / 86_400_000 + 1) / 7,
  );
  return `${String(isoYear).padStart(4, "0")}-W${
    String(week).padStart(2, "0")
  }`;
}

/** Returns whether `value` is a real `YYYY-Www` week key (`W01..W53`). */
export function isValidUtcIsoWeekKey(value: string): boolean {
  const match = ISO_WEEK_KEY_RE.exec(value);
  if (!match) {
    return false;
  }
  const year = Number(match[1]);
  const week = Number(match[2]);
  // JS Date.UTC maps years 0..99 to 1900..1999; reject those ambiguous years
  // instead of validating against the wrong calendar year.
  if (year < 100) {
    return false;
  }
  return week >= 1 && week <= isoWeeksInYear(year);
}

/**
 * Formats a UTC instant as ISO-8601 with `Z`, omitting a zero millisecond
 * fraction so frozen fixtures (`...T12:00:00Z`) stay byte-identical while
 * non-zero fractions (`...T12:00:00.250Z`) are preserved.
 */
export function formatUtcTimestamp(date: Date): string {
  const iso = date.toISOString();
  return iso.endsWith(".000Z") ? `${iso.slice(0, -5)}Z` : iso;
}
