/**
 * Recursive, lexicographically sorted compact UTF-8 JSON canonicalizer.
 *
 * Matches Dart's `canonicalizeJson` (`lib/core/crypto/identity_service.dart`)
 * byte-for-byte: object keys are sorted by UTF-16 code unit order
 * (`a < b ? -1 : a > b ? 1 : 0`), arrays preserve order, no whitespace is
 * emitted, and valid Unicode characters are preserved unescaped.
 */

export type JsonValue =
  | string
  | number
  | boolean
  | null
  | JsonValue[]
  | { [key: string]: JsonValue };

/**
 * Serializes a JSON value as compact canonical UTF-8 JSON.
 *
 * Throws a `TypeError` for non-finite numbers or non-JSON values.
 */
export function canonicalizeJson(value: unknown): string {
  return JSON.stringify(canonicalizeValue(value));
}

function canonicalizeValue(value: unknown): JsonValue {
  if (value === null) {
    return null;
  }
  if (typeof value === "boolean" || typeof value === "string") {
    return value;
  }
  if (typeof value === "number") {
    if (!Number.isFinite(value)) {
      throw new TypeError("Canonical JSON numbers must be finite.");
    }
    return value;
  }
  if (Array.isArray(value)) {
    return value.map((item) => canonicalizeValue(item));
  }
  if (isPlainObject(value)) {
    const keys = Object.keys(value).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
    const sorted: { [key: string]: JsonValue } = {};
    for (const key of keys) {
      const entry = value[key];
      if (entry === undefined) {
        throw new TypeError(
          "Canonical JSON objects must not contain undefined values.",
        );
      }
      sorted[key] = canonicalizeValue(entry);
    }
    return sorted;
  }
  throw new TypeError("Unsupported value type in canonical JSON.");
}

/**
 * Returns true if `value` is a non-null, non-array plain JSON object.
 */
export function isPlainObject(
  value: unknown,
): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    return false;
  }
  const proto = Object.getPrototypeOf(value);
  return proto === Object.prototype || proto === null;
}
