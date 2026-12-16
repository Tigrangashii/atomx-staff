/**
 * Invoice maths and wording. Money runs on whole cents, with the same rounding
 * as the database (half up): each line first, then the discount, then VAT on
 * what is left, so the number on the PDF is the number the database stores.
 */
export const LANGUAGES = {
  sq: "Shqip",
  en: "English",
  de: "Deutsch",
} as const;
export type InvoiceLanguage = keyof typeof LANGUAGES;

export interface InvoiceLine {
  description: string;
  /** Unit of the quantity, e.g. "orë"; optional. */
  unit?: string | null;
  quantity: number;
  unit_price: number;
}

/** Whole cents of one line: quantity has up to 3 decimals, price up to 2. */
export function lineCents(line: { quantity: number; unit_price: number }) {
  const thousandths = Math.round(Number(line.quantity) * 1000);
  const cents = Math.round(Number(line.unit_price) * 100);
  return Math.floor((thousandths * cents + 500) / 1000);
}

export function invoiceTotals(
  lines: { quantity: number; unit_price: number }[],
  vatPercent: number,
  discount = 0,
) {
  const subtotal = lines.reduce((n, line) => n + lineCents(line), 0);
  const off = Math.min(subtotal, Math.round(Number(discount || 0) * 100));
  const net = subtotal - off;
  const hundredths = Math.round(Number(vatPercent || 0) * 100);
  const vat = Math.floor((net * hundredths + 5000) / 10000);
  return {
    subtotal: subtotal / 100,
    discount: off / 100,
    net: net / 100,
    vat: vat / 100,
    total: (net + vat) / 100,
  };
}

/** Days from the issue date to the due date. */
export function termDays(issue: string, due: string) {
  const ms = (d: string) =>
    Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10));
  return Math.round((ms(due) - ms(issue)) / 86_400_000);
}

export function addDays(date: string, days: number) {
  const d = new Date(
    Date.UTC(+date.slice(0, 4), +date.slice(5, 7) - 1, +date.slice(8, 10)),
  );
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** 2026-12-15 becomes 15.12.2026 in every language. */
export const invoiceDate = (date: string) =>
  `${date.slice(8, 10)}.${date.slice(5, 7)}.${date.slice(0, 4)}`;

const SYMBOLS: Record<string, string> = { EUR: "€", USD: "$", CHF: "CHF" };

/** 44050 becomes "44,050.00 €" (German: 44'050.00). */
export function invoiceMoney(
  value: number,
  currency: string,
  language: InvoiceLanguage = "sq",
) {
  const [whole, cents] = Math.abs(value).toFixed(2).split(".");
  const group = language === "de" ? "'" : ",";
  const grouped = whole!.replace(/\B(?=(\d{3})+(?!\d))/g, group);
  return `${value < 0 ? "−" : ""}${grouped}.${cents} ${SYMBOLS[currency] ?? currency}`;
}

export interface InvoiceWords {
  invoice: string;
  details: string;
  number: string;
  issueDate: string;
  supplyDate: string;
  dueDate: string;
  parties: string;
  issuer: string;
  client: string;
  issuerTaxId: string;
  vatId: string;
  businessId: string;
  taxId: string;
  address: string;
  contact: string;
  phone: string;
  representative: string;
  services: string;
  nr: string;
  service: string;
  unit: string;
  quantity: string;
  unitPrice: string;
  vat: string;
  valueExVat: string;
  summary: string;
  subtotal: string;
  discount: string;
  totalDue: string;
  payment: string;
  currency: string;
  method: string;
  transfer: string;
  bank: string;
  iban: string;
  bic: string;
  reference: string;
  note: string;
  forIssuer: string;
  forClient: string;
  page: string;
  of: string;
}

export const WORDS: Record<InvoiceLanguage, InvoiceWords> = {
  sq: {
    invoice: "FATURË",
    details: "TË DHËNAT E FATURËS",
    number: "Nr. i faturës",
    issueDate: "Data e lëshimit",
    supplyDate: "Data e furnizimit",
    dueDate: "Afati i pagesës",
    parties: "PALËT KONTRAKTUESE",
    issuer: "LËSHUESI",
    client: "KLIENTI",
    issuerTaxId: "NUI / Nr. fiskal",
    vatId: "Nr. TVSh",
    businessId: "Nr. i biznesit",
    taxId: "Nr. fiskal",
    address: "Adresa",
    contact: "Kontakt",
    phone: "Telefon",
    representative: "Përfaqësues",
    services: "PËRSHKRIMI I SHËRBIMEVE",
    nr: "Nr.",
    service: "Shërbimi / Moduli",
    unit: "Nj.",
    quantity: "Sasia",
    unitPrice: "Çmimi/nj.",
    vat: "TVSH",
    valueExVat: "Vlera pa TVSH",
    summary: "PËRMBLEDHJE E FATURIMIT",
    subtotal: "Nëntotali pa TVSH",
    discount: "Zbritje",
    totalDue: "TOTALI PËR PAGESË",
    payment: "PAGESA DHE TË DHËNAT BANKARE",
    currency: "Monedha",
    method: "Mënyra e pagesës",
    transfer: "Transfer bankar",
    bank: "Banka",
    iban: "IBAN",
    bic: "SWIFT / BIC",
    reference: "Referenca",
    note: "Shënim",
    forIssuer: "PËR LËSHUESIN",
    forClient: "PËR KLIENTIN",
    page: "Faqja",
    of: "nga",
  },
  en: {
    invoice: "INVOICE",
    details: "INVOICE DETAILS",
    number: "Invoice no.",
    issueDate: "Issue date",
    supplyDate: "Supply date",
    dueDate: "Due date",
    parties: "CONTRACTING PARTIES",
    issuer: "ISSUER",
    client: "CLIENT",
    issuerTaxId: "Tax / ID no.",
    vatId: "VAT no.",
    businessId: "Business no.",
    taxId: "Tax no.",
    address: "Address",
    contact: "Contact",
    phone: "Phone",
    representative: "Representative",
    services: "DESCRIPTION OF SERVICES",
    nr: "No.",
    service: "Service / Module",
    unit: "Unit",
    quantity: "Qty",
    unitPrice: "Price/unit",
    vat: "VAT",
    valueExVat: "Amount excl. VAT",
    summary: "BILLING SUMMARY",
    subtotal: "Subtotal excl. VAT",
    discount: "Discount",
    totalDue: "TOTAL DUE",
    payment: "PAYMENT AND BANK DETAILS",
    currency: "Currency",
    method: "Payment method",
    transfer: "Bank transfer",
    bank: "Bank",
    iban: "IBAN",
    bic: "SWIFT / BIC",
    reference: "Reference",
    note: "Note",
    forIssuer: "FOR THE ISSUER",
    forClient: "FOR THE CLIENT",
    page: "Page",
    of: "of",
  },
  de: {
    invoice: "RECHNUNG",
    details: "RECHNUNGSDATEN",
    number: "Rechnungsnr.",
    issueDate: "Rechnungsdatum",
    supplyDate: "Leistungsdatum",
    dueDate: "Zahlbar bis",
    parties: "VERTRAGSPARTEIEN",
    issuer: "AUSSTELLER",
    client: "KUNDE",
    issuerTaxId: "Steuer-/ID-Nr.",
    vatId: "MwSt-Nr.",
    businessId: "Firmennr.",
    taxId: "Steuernr.",
    address: "Adresse",
    contact: "Kontakt",
    phone: "Telefon",
    representative: "Vertreter",
    services: "LEISTUNGSBESCHREIBUNG",
    nr: "Nr.",
    service: "Leistung / Modul",
    unit: "Einh.",
    quantity: "Menge",
    unitPrice: "Preis/Einh.",
    vat: "MwSt",
    valueExVat: "Betrag ohne MwSt",
    summary: "ABRECHNUNGSÜBERSICHT",
    subtotal: "Zwischensumme ohne MwSt",
    discount: "Rabatt",
    totalDue: "GESAMTBETRAG",
    payment: "ZAHLUNG UND BANKVERBINDUNG",
    currency: "Währung",
    method: "Zahlungsart",
    transfer: "Banküberweisung",
    bank: "Bank",
    iban: "IBAN",
    bic: "SWIFT / BIC",
    reference: "Referenz",
    note: "Hinweis",
    forIssuer: "FÜR DEN AUSSTELLER",
    forClient: "FÜR DEN KUNDEN",
    page: "Seite",
    of: "von",
  },
};

/** What an invoice needs to be drawn; an issued one keeps its own issuer copy. */
export interface InvoiceDocument {
  number: string | null;
  language: InvoiceLanguage;
  currency: string;
  issue_date: string;
  supply_date: string | null;
  due_date: string;
  vat_percent: number;
  discount_amount: number;
  payment_method: string | null;
  summary: string | null;
  lines: InvoiceLine[];
  notes: string | null;
  client_name: string;
  client_address: string | null;
  client_tax_id: string | null;
  client_business_id: string | null;
  client_phone: string | null;
  client_contact: string | null;
  issuer: {
    legal_name: string | null;
    address: string | null;
    tax_id: string | null;
    vat_id: string | null;
    bank_name: string | null;
    iban: string | null;
    bic: string | null;
    email: string | null;
    phone: string | null;
  };
}
