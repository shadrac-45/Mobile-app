"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const {
  DEMO_PIN,
  RECOVERY_CODE,
  OPENING_BALANCE,
  OPENING_SAVINGS,
  maskAccount,
  getFirstName,
  formatMoney,
  formatSignedMoney,
  calculateFee,
  calculateLoanQuote,
  lookupRecipient,
  lookupCustomerRef,
  resolveAutomaticOutcome,
  validateTransferAmount,
  validateBillAmount,
  validateAirtimeInput,
  filterHistoryTransactions,
  createInitialTransactions,
} = require("./app.js");

const tests = [];
function test(name, fn) {
  tests.push({ name, fn });
}

test("PWA installability: manifest, service worker, and 192/512 icons exist", () => {
  const manifest = JSON.parse(fs.readFileSync(path.join(__dirname, "manifest.webmanifest"), "utf8"));
  assert.strictEqual(manifest.name, "Ember Bank");
  assert.strictEqual(manifest.display, "standalone");
  assert.ok(manifest.icons.some((i) => i.sizes === "192x192"));
  assert.ok(manifest.icons.some((i) => i.sizes === "512x512"));

  assert.ok(fs.statSync(path.join(__dirname, "assets", "icon-192.png")).size > 1000);
  assert.ok(fs.statSync(path.join(__dirname, "assets", "icon-512.png")).size > 5000);
  assert.ok(fs.statSync(path.join(__dirname, "assets", "ember-bank-logo.png")).size > 10000);

  const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
  const sw = fs.readFileSync(path.join(__dirname, "sw.js"), "utf8");
  const css = fs.readFileSync(path.join(__dirname, "styles.css"), "utf8");
  assert.ok(html.includes('rel="manifest" href="manifest.webmanifest"'));
  assert.ok(sw.includes("ember-bank-v5"));
  assert.ok(css.includes("@media (display-mode: standalone)"));
  assert.ok(css.includes("--screen-px: 18px") && css.includes("scrollbar-width: none"));
  assert.ok(css.includes(".phone-frame svg") && css.includes(".detail-row > svg") && css.includes(".alert-row > svg"));
});

test("Accounts & formatting: Everyday + Savings Vault balances and GH₵ formatting", () => {
  assert.strictEqual(DEMO_PIN, "1234");
  assert.strictEqual(RECOVERY_CODE, "482913");
  assert.strictEqual(OPENING_BALANCE, 4827.5);
  assert.strictEqual(OPENING_SAVINGS, 1650.0);
  assert.strictEqual(maskAccount("1029384756"), "•••• 4756");
  assert.strictEqual(formatMoney(4827.5), "GH₵ 4,827.50");
  assert.strictEqual(formatSignedMoney(320, "out"), "−GH₵ 320.00");
  assert.strictEqual(formatSignedMoney(1200, "in"), "+GH₵ 1,200.00");
  assert.strictEqual(getFirstName("Alex Mensah"), "Alex");
});

test("Send Money: bank account & Mobile Money lookup, tiered fees, and validation", () => {
  assert.strictEqual(lookupRecipient("1000200030", "Accra Trust Bank", "bank").name, "Kofi Boateng");
  assert.strictEqual(lookupRecipient("2000300040", "GoldCoast Commercial Bank", "bank").name, "Ama Serwaa");
  assert.strictEqual(lookupRecipient("3000400050", "Savannah Rural Bank", "bank").name, "Kwame Mensah");
  assert.strictEqual(lookupRecipient("9999999999", "Accra Trust Bank", "bank").found, false);

  const momoKnown = lookupRecipient("0542871934", "AirtelEmber MoMo", "momo", "Alex Mensah");
  assert.strictEqual(momoKnown.found, true);
  assert.strictEqual(momoKnown.name, "Ama Boateng");
  assert.strictEqual(lookupRecipient("1234567890", "AirtelEmber MoMo", "momo").found, false);

  assert.strictEqual(calculateFee("transfer", 200), 1.0);
  assert.strictEqual(calculateFee("transfer", 500.01), 2.5);
  assert.strictEqual(validateTransferAmount("", OPENING_BALANCE).valid, false);
  assert.strictEqual(validateTransferAmount("4826", OPENING_BALANCE).valid, false);
  const ok = validateTransferAmount("200", OPENING_BALANCE);
  assert.strictEqual(ok.valid, true);
  assert.strictEqual(ok.total, 201.0);
});

test("Ember Flex Loan offer estimator calculates flat monthly interest accurately", () => {
  const q = calculateLoanQuote(1000, 6);
  assert.strictEqual(q.interest, 108);
  assert.strictEqual(q.totalRepay, 1108);
  assert.strictEqual(q.monthly, 184.67);
});

test("Bills, Airtime & Data, and safety outcomes (Pending & both Failed types)", () => {
  assert.strictEqual(lookupCustomerRef("0542871934", "Shadrach").name, "Ama Boateng");
  assert.strictEqual(lookupCustomerRef("0245550101", "Shadrach").name, "Shadrach");
  assert.strictEqual(validateBillAmount("100", OPENING_BALANCE).total, 102.0);
  assert.strictEqual(validateAirtimeInput("0245550101", "25", OPENING_BALANCE).total, 25);

  assert.strictEqual(resolveAutomaticOutcome("bill", "City Water Services", "auto"), "pending");
  assert.strictEqual(resolveAutomaticOutcome("bill", "FibreNet Services", "auto"), "failed_not_deducted");
  assert.strictEqual(resolveAutomaticOutcome("transfer", "", "drop_after_pin"), "pending_connection_lost");
  assert.strictEqual(resolveAutomaticOutcome("airtime", "", "failed_deducted"), "failed_deducted");
});

test("History search & filters match realistic initial transactions", () => {
  const txs = createInitialTransactions();
  assert.strictEqual(txs.length, 4);
  assert.strictEqual(txs[0].name, "QuickMart Online");
  assert.strictEqual(txs[1].name, "Meridian Payroll");
  assert.strictEqual(txs[2].name, "Volta Power Co.");
  assert.strictEqual(txs[3].name, "Kofi Boateng");
  assert.strictEqual(filterHistoryTransactions(txs, { status: "Pending" }).length, 1);
  assert.strictEqual(filterHistoryTransactions(txs, { query: "QuickMart" }).length, 1);
});

let passed = 0;
for (const t of tests) {
  t.fn();
  passed += 1;
  console.log(`PASS: ${t.name}`);
}
console.log(`\n${passed}/${tests.length} Ember Bank PWA & banking tests passed.`);
