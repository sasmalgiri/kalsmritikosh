// Review 2026-12-12 — the production D1Store against real SQLite (node:sqlite, the relay's own schema.sql), standing in for
// Cloudflare D1: a batch runs as one transaction, as D1's does. Other requests are simulated by writes between the
// store's own statements (never inside a batch — D1 runs a batch as one SQL transaction). Run: npm test
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { D1Store, type D1Like, type D1Statement } from "../src/store.ts";

type Hook = (sql: string) => void;

/** A D1-shaped wrapper over node:sqlite. `between` runs before every statement executed on its own (a concurrent
 *  request's write); a batch runs inside BEGIN … COMMIT with no hook in between. */
function sqliteD1(between: { hook?: Hook } = {}): { d1: D1Like; db: DatabaseSync } {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  let inBatch = false;
  const statement = (sql: string, values: unknown[]): D1Statement & { exec(): { changes: number; rows: unknown[] } } => {
    const exec = () => {
      if (!inBatch) between.hook?.(sql);
      // D1 binds "?1", "?2" … by number; node:sqlite binds numbered parameters only by name, so each becomes ":pN".
      const p = db.prepare(sql.replace(/\?(\d+)/g, ":p$1"));
      const named: Record<string, string | number | null> = {};
      for (const m of sql.matchAll(/\?(\d+)/g)) named[`p${m[1]}`] = values[Number(m[1]) - 1] as string | number | null;
      if (/^\s*SELECT/i.test(sql) || /RETURNING/i.test(sql)) return { changes: 0, rows: p.all(named) as unknown[] };
      return { changes: Number(p.run(named).changes), rows: [] };
    };
    return {
      exec,
      async run() { return { meta: { changes: exec().changes } }; },
      async first<T>() { return (exec().rows[0] ?? null) as T | null; },
      async all<T>() { return { results: exec().rows as T[] }; },
    };
  };
  const d1: D1Like = {
    prepare(sql: string) { return { bind: (...values: unknown[]) => statement(sql, values) }; },
    async batch(statements: D1Statement[]) {
      inBatch = true;
      db.exec("BEGIN");
      try {
        const out = statements.map((s) => {
          const r = (s as unknown as { exec(): { changes: number; rows: unknown[] } }).exec();
          return { results: r.rows, meta: { changes: r.changes } };
        });
        db.exec("COMMIT");
        return out;
      } catch (e) { db.exec("ROLLBACK"); throw e; } finally { inBatch = false; }
    },
  };
  return { d1, db };
}

const SUB = "2000000123456789", PERIOD = "2026-11-15T00:00:00.000Z", DAY = "2026-12-12";

test("D1: what is left of the allowance is taken in one transaction — under contention it never falls back to bought packs", async () => {
  const between: { hook?: Hook } = {};
  const { d1, db } = sqliteD1(between);
  const store = new D1Store(d1);
  db.prepare("INSERT INTO allowance (sub, period, used) VALUES (?, ?, ?)").run(SUB, PERIOD, 90);
  db.prepare("INSERT INTO topups (transaction_id, sub, product_id, purchased_at, credits, remaining, revoked) VALUES (?, ?, ?, ?, ?, ?, 0)")
    .run("3000000000000001", SUB, "credits500", 1, 500, 500);
  // Another request takes one allowance credit before each of this request's own allowance statements.
  between.hook = (sql) => {
    if (/allowance/i.test(sql) && !/INSERT/i.test(sql)) db.prepare("UPDATE allowance SET used = MIN(100, used + 1) WHERE sub = ?").run(SUB);
  };
  const r = await store.reserveCredits(SUB, PERIOD, 100, DAY, 10_000, 30);
  assert.ok(r.ok);
  const used = (db.prepare("SELECT used FROM allowance WHERE sub = ?").get(SUB) as { used: number }).used;
  assert.equal(used, 100, "the allowance is used up exactly, never beyond it");
  assert.ok(r.fromAllowance > 0, `allowance left was taken (${r.fromAllowance}), not skipped for the packs`);
  const packs = r.fromTopUps.reduce((s, t) => s + t.n, 0);
  assert.equal(r.fromAllowance + packs, 30, "all or nothing");
  assert.equal((db.prepare("SELECT remaining FROM topups").get() as { remaining: number }).remaining, 500 - packs);
});

test("D1: the allowance and the packs never go below zero; not enough gives everything back", async () => {
  const { d1, db } = sqliteD1();
  const store = new D1Store(d1);
  db.prepare("INSERT INTO allowance (sub, period, used) VALUES (?, ?, ?)").run(SUB, PERIOD, 95);
  const r = await store.reserveCredits(SUB, PERIOD, 100, DAY, 10_000, 30);
  assert.equal(r.ok, false);
  assert.equal((db.prepare("SELECT used FROM allowance WHERE sub = ?").get(SUB) as { used: number }).used, 95, "given back");
  assert.equal((db.prepare("SELECT used FROM daily WHERE sub = ?").get(SUB) as { used: number }).used, 0);
  // The whole request fits: one conditional update.
  const ok = await store.reserveCredits(SUB, PERIOD, 100, DAY, 10_000, 5);
  assert.ok(ok.ok && ok.fromAllowance === 5);
});

test("D1 (stranded packs): a linked account's packs are spent after the account's own, oldest first; the balance counts both", async () => {
  const { d1, db } = sqliteD1();
  const store = new D1Store(d1);
  const add = db.prepare("INSERT INTO topups (transaction_id, sub, product_id, purchased_at, credits, remaining, revoked) VALUES (?, ?, ?, ?, ?, ?, 0)");
  add.run("p-linked", "token:abc", "credits500", 1, 500, 500);   // older, but another account's
  add.run("p-own", SUB, "credits500", 2, 500, 10);
  const r = await store.reserveCredits(SUB, PERIOD, 0, DAY, 10_000, 30, ["token:abc"]);
  assert.ok(r.ok);
  assert.deepEqual(r.fromTopUps, [{ id: "p-own", n: 10 }, { id: "p-linked", n: 20 }]);
  assert.equal((await store.balance(SUB, PERIOD, DAY, ["token:abc"])).topUps, 480);
  assert.equal((await store.balance(SUB, PERIOD, DAY)).topUps, 0, "without the link only the account's own packs");
  // Without the link, the other account's packs are never touched.
  const alone = await store.reserveCredits(SUB, PERIOD, 0, DAY, 10_000, 1);
  assert.equal(alone.ok, false);
});
