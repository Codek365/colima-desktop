const SENSITIVE_KEY_PATTERN =
  /(secret|token|password|passwd|pwd|api[_-]?key|private[_-]?key|auth|credential|jwt|session|cookie|dsn|connection[_-]?string|webhook|signing|bearer|oauth|cert)/i;

const INLINE_SECRET_PATTERNS: Array<[RegExp, string]> = [
  // Credentials embedded in URLs: https://user:secret@host
  [/([a-zA-Z][a-zA-Z0-9+.-]*:\/\/[^:\s/@]+:)([^@\s]+)(@)/g, "$1[REDACTED]$3"],
  // Bearer / Basic tokens
  [/\b(Bearer|Basic)\s+[A-Za-z0-9._~+/-]+=*/gi, "$1 [REDACTED]"],
  // Well-known key prefixes
  [/\b(sk-[A-Za-z0-9_-]{12,}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{20,}|AKIA[0-9A-Z]{16})\b/g, "[REDACTED]"],
  // Generic key=value or key: value assignments inside log lines
  [/\b((?:password|passwd|pwd|secret|token|api_key|apikey|access_key|private_key|authorization)\s*[=:]\s*)(?:"[^"]*"|'[^']*'|[^\s,;]+)/gi, "$1[REDACTED]"]
];

export function isSensitiveEnvKey(key: string): boolean {
  return SENSITIVE_KEY_PATTERN.test(key);
}

export function redactInlineSecrets(text: string): string {
  let result = text;
  for (const [pattern, replacement] of INLINE_SECRET_PATTERNS) {
    result = result.replace(pattern, replacement);
  }
  return result;
}

export function redactEnvList(envEntries: string[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const entry of envEntries) {
    const eqIndex = entry.indexOf("=");
    if (eqIndex <= 0) continue;
    const key = entry.slice(0, eqIndex);
    const val = entry.slice(eqIndex + 1);
    if (isSensitiveEnvKey(key)) {
      out[key] = "[REDACTED]";
    } else {
      out[key] = redactInlineSecrets(val);
    }
  }
  return out;
}
