import assert from "node:assert/strict";
import type { IncomingMessage, ServerResponse } from "node:http";
import { handlePinballRulesheetProxyRequest } from "../shared/vite/pinballRulesheetProxy";
import {
  preferredRulesheetLink,
  rulesheetLinksForMachine,
  selectedRulesheetLink,
  usesRulesheetReader,
  parseMatchPlayOpdbExport,
  referenceLinkProvider,
  type LibraryGame,
  type ReferenceLink,
} from "../lpl-library/src/lib/libraryData";

class MemoryResponse {
  statusCode = 200;
  headers = new Map<string, string>();
  body = "";

  setHeader(name: string, value: string | number | readonly string[]) {
    this.headers.set(name.toLowerCase(), String(value));
    return this;
  }

  end(value: string = "") {
    this.body = value;
    return this;
  }
}

const legacyUrl = "https://tiltforums.com/t/game/7210";
const prsLink: ReferenceLink = {
  label: "Rulesheet (Pinball Rule Sheets)",
  url: "https://pinballrulesheets.com/stern/game",
  provider: "pinballrulesheets",
  localPath: null,
  legacyUrls: [legacyUrl],
};
assert.equal(referenceLinkProvider(prsLink), "prs");
assert.equal(preferredRulesheetLink({
  rulesheetLinks: [
    {
      label: "Rulesheet (TF)",
      url: legacyUrl,
      provider: "tf",
      localPath: null,
    },
    prsLink,
  ],
  rulesheetUrl: prsLink.url,
} as LibraryGame), prsLink);

const originalFetch = globalThis.fetch;
globalThis.fetch = async () => new Response(`
  <html><body>
    <nav>Navigation</nav>
    <section class="inner" id="main_content">
      <h1 id="heading--game" onload="bad()">Game</h1>
      <a href="#heading--game">Contents</a>
      <img src="../images/game.png" onerror="bad()">
      <a href="javascript:bad()">Unsafe</a>
      <script>bad()</script>
    </section>
    <footer>Footer</footer>
  </body></html>
`, {
  status: 200,
  headers: { "content-type": "text/html; charset=utf-8" },
});

try {
  const request = {
    method: "GET",
    url: `/pinball/api/rulesheet.php?provider=pinballrulesheets&url=${encodeURIComponent(prsLink.url)}&legacy_url=${encodeURIComponent(legacyUrl)}`,
  } as IncomingMessage;
  const response = new MemoryResponse();
  const handled = await handlePinballRulesheetProxyRequest(
    request,
    response as unknown as ServerResponse,
  );

  assert.equal(handled, true);
  assert.equal(response.statusCode, 200);
  const payload = JSON.parse(response.body) as { provider: string; body: string };
  assert.equal(payload.provider, "prs");
  assert.match(payload.body, /Source: Pinball Rule Sheets/);
  assert.match(payload.body, /Migrated from Tilt Forums\./);
  assert.match(payload.body, /href="#heading--game"/);
  assert.match(payload.body, /src="https:\/\/pinballrulesheets\.com\/images\/game\.png"/);
  assert.doesNotMatch(payload.body, /Navigation|Footer|onload|onerror|javascript:|<script/i);
} finally {
  globalThis.fetch = originalFetch;
}

const machine = { opdbId: "G1-M1", practiceIdentity: "G1" };
const row = (provider: string, url: string | null) => ({
  provider, url, label: "Rulesheet", localPath: null, sourceUrl: null,
  isActive: true, isHidden: false, priority: 0,
});
const oldPrimer = "https://pinballprimer.github.io/Game_A.html?edition=2#start";
const currentPrimer = "https://pinballprimer.org/Game_A.html?edition=2#start";
const secondPrimer = "https://pinballprimer.org/Game_B.html";
const original = "https://pinball.org/rules/game.txt";
const mirror = "https://data.pinprof.com/pinball/source-mirrors/papa/game.txt";
const rows = [
  row("jlp", "https://pinballcards.net/game"),
  row("pp", secondPrimer),
  row("pp", oldPrimer),
  row("pp", currentPrimer),
  { ...row("papa", mirror), sourceUrl: original },
  row("pinballrulesheets", prsLink.url),
  { ...row("tf", legacyUrl), isActive: false },
  { ...row("tf", legacyUrl + "1"), isHidden: true },
  { ...row("pinprof", null), localPath: "/pinball/rulesheets/G1-rulesheet.md", label: "Rulesheet (Author)" },
  row("prof", "https://pillyliu.com/pinball/rulesheets/G1-rulesheet.md"),
];
const byId = new Map([["G1", rows]]);
const { links, localPath } = rulesheetLinksForMachine(machine.opdbId, machine, byId);
assert.deepEqual(links.map(referenceLinkProvider), ["local", "prs", "papa", "pp", "pp", "jlp"]);
assert.deepEqual(links[1].legacyUrls, [legacyUrl]);
assert.equal(links[2].sourceUrl, original);
assert.equal(links[2].url, mirror);
assert.equal(links[3].url, currentPrimer);
const game = { rulesheetLinks: links, rulesheetLocal: localPath } as LibraryGame;
assert.equal(preferredRulesheetLink(game)?.label, "Rulesheet (Author)");
assert.equal(selectedRulesheetLink(game, "pinprof", null), links[0]);
assert.equal(selectedRulesheetLink(game, "tf", null), links[1]);
assert.equal(selectedRulesheetLink(game, "pp", oldPrimer), links[3]);
assert.equal(selectedRulesheetLink(game, "pp", secondPrimer), links[4]);
assert.equal(selectedRulesheetLink(game, "pp", "https://example.org"), null);
assert.equal(selectedRulesheetLink(game, "bob", null), null);
assert.ok(links.every(usesRulesheetReader));
assert.equal(usesRulesheetReader({ ...prsLink, provider: "external", url: "https://sternpinball.com/game.pdf" }), false);
assert.equal(usesRulesheetReader({ ...prsLink, url: "https://pinballnews.com/game" }), false);
assert.deepEqual(rulesheetLinksForMachine("GRveZ-M4oyo", machine, byId).links, []);
byId.set(machine.opdbId, [row("bob", "https://rules.silverballmania.com/rules/G1")]);
assert.deepEqual(rulesheetLinksForMachine(machine.opdbId, machine, byId).links.map(referenceLinkProvider), ["bob"]);
byId.set("G1-M1-A1", [rows[0]]);
assert.deepEqual(rulesheetLinksForMachine("G1-M1-A1", machine, byId).links.map(referenceLinkProvider), ["jlp"]);
assert.deepEqual(parseMatchPlayOpdbExport({ machines: [], aliases: [], machineGroups: [] }, new Map()).machines, []);

try {
  globalThis.fetch = async url => {
    assert.equal(url, currentPrimer);
    return new Response("<h1>Game A</h1>");
  };
  for (const url of [oldPrimer, currentPrimer, "https://www.pinballprimer.org/Game_A.html?edition=2#start"]) {
    const response = new MemoryResponse();
    await handlePinballRulesheetProxyRequest({
      method: "GET", url: "/pinball/api/rulesheet.php?provider=pp&url=" + encodeURIComponent(url),
    } as IncomingMessage, response as unknown as ServerResponse);
    assert.equal(response.statusCode, 200);
    assert.ok(JSON.parse(response.body).body.includes(currentPrimer));
  }
} finally {
  globalThis.fetch = originalFetch;
}

try {
  globalThis.fetch = async url => url === mirror
    ? new Response("Archive text", { headers: { "content-type": "text/plain" } })
    : Response.json({ records: [rows[4]] });
  const response = new MemoryResponse();
  await handlePinballRulesheetProxyRequest({
    method: "GET", url: "/pinball/api/rulesheet.php?provider=papa&url=" + encodeURIComponent(mirror),
  } as IncomingMessage, response as unknown as ServerResponse);
  const payload = JSON.parse(response.body);
  assert.equal(payload.url, mirror);
  assert.equal(payload.sourceUrl, original);
  assert.ok(payload.body.includes(original));
} finally {
  globalThis.fetch = originalFetch;
}

console.log("Rulesheet resolution, attribution and proxy checks passed.");
