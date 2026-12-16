import { test } from "node:test";
import assert from "node:assert/strict";
import {
  addDays,
  invoiceDate,
  invoiceMoney,
  invoiceTotals,
  lineCents,
  termDays,
  WORDS,
} from "../shared/utils/invoices.ts";

test("lines round half up to the cent, then VAT is taken on the net", () => {
  // 1.5 x 33.33 = 49.995, which must become 50.00, never 49.99.
  assert.equal(lineCents({ quantity: 1.5, unit_price: 33.33 }), 5000);
  assert.deepEqual(
    invoiceTotals(
      [
        { quantity: 3, unit_price: 100.1 },
        { quantity: 1.5, unit_price: 33.33 },
      ],
      8.1,
    ),
    { subtotal: 350.3, discount: 0, net: 350.3, vat: 28.37, total: 378.67 },
  );
});

test("no VAT leaves total equal to net, and the cents never drift", () => {
  assert.deepEqual(invoiceTotals([{ quantity: 1, unit_price: 0.1 }], 0), {
    subtotal: 0.1,
    discount: 0,
    net: 0.1,
    vat: 0,
    total: 0.1,
  });
  // 3 x 0.10 must be exactly 0.30 (floating point would give 0.30000000000000004).
  assert.equal(lineCents({ quantity: 3, unit_price: 0.1 }), 30);
  assert.equal(
    invoiceTotals([{ quantity: 1000000, unit_price: 999.99 }], 18).total,
    1179988200,
  );
});

test("dates are written day first and terms are counted in days", () => {
  assert.equal(invoiceDate("2026-12-05"), "05.12.2026");
  assert.equal(termDays("2026-12-15", "2027-01-14"), 30);
  assert.equal(addDays("2026-12-15", 30), "2027-01-14");
});

test("every language has every word", () => {
  const keys = Object.keys(WORDS.sq).sort();
  for (const language of ["en", "de"]) {
    assert.deepEqual(Object.keys(WORDS[language]).sort(), keys);
    for (const key of keys)
      assert.ok(WORDS[language][key], `${language}.${key}`);
  }
});

test("the discount comes off before VAT, like the sample invoice", () => {
  // 44,050.00 with 18% VAT is 7,929.00 and 51,979.00 in all.
  const lines = [
    { quantity: 1100, unit_price: 40 },
    { quantity: 1, unit_price: 50 },
  ];
  assert.deepEqual(invoiceTotals(lines, 18), {
    subtotal: 44050,
    discount: 0,
    net: 44050,
    vat: 7929,
    total: 51979,
  });
  const off = invoiceTotals(lines, 18, 650);
  assert.deepEqual([off.net, off.vat, off.total], [43400, 7812, 51212]);
  // A discount larger than the lines can never make the total negative.
  assert.equal(invoiceTotals(lines, 18, 99999).total, 0);
});

test("money is written like the sample: 44,050.00 € (German: 44'050.00)", () => {
  assert.equal(invoiceMoney(44050, "EUR"), "44,050.00 €");
  assert.equal(invoiceMoney(44050, "CHF", "de"), "44'050.00 CHF");
  assert.equal(invoiceMoney(-5, "USD"), "−5.00 $");
});
