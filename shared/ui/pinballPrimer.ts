// Keep the GitHub Pages identity readable for published catalogs and cached responses.
export function primerUrl(raw: string, legacy = false): string {
  try {
    const url = new URL(raw);
    if (!["pinballprimer.github.io", "pinballprimer.org", "www.pinballprimer.org"].includes(url.hostname)
      || !["http:", "https:"].includes(url.protocol) || url.username || url.password || url.port) return raw;
    url.protocol = "https:";
    url.hostname = legacy ? "pinballprimer.github.io" : "pinballprimer.org";
    return url.href;
  } catch {
    return raw;
  }
}
