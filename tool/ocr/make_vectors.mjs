// OCR vectors from the web's real mapper, for test/fixtures/ocr_vectors.json.
// Copy documentMapper.js and phone.js into a folder outside both repos, kept in
// their repo paths, with libphonenumber-js installed there, then:
//   node tool/ocr/make_vectors.mjs <folder>/connectum-plugins/ocr/frontend/documentMapper.js
// See docs/ocr-fill-from-document.md. All sample text is invented.
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

// The mapper's own country comes from the browser's language.
Object.defineProperty(globalThis, "navigator", { value: { languages: ["en-IN"] }, configurable: true });

const source = path.resolve(process.argv[2]);
const copy = path.join(path.dirname(source), "documentMapper.exposed.mjs");
fs.writeFileSync(copy, fs.readFileSync(source, "utf8") + "\nexport { norm, words, hash53, hashOf, looksLikeLabel, labelKey, shapeOf };\n");
const m = await import(pathToFileURL(copy));

const strings = [
  "பெயர்", "பிறந்த தேதி: 04/07/1990", "இந்திய அரசு", "పేరు", "పుట్టిన తేదీ", "భారత ప్రభుత్వం", "ಹೆಸರು", "ಜನ್ಮ ದಿನಾಂಕ", "ಭಾರತ ಸರ್ಕಾರ",
  "नाम", "जन्म तिथि / DOB", "भारत सरकार", "الاسم", "تاريخ الميلاد: ١٩٩٠", "حكومة", "Prénom", "Adresse électronique", "ÅNGSTRÖM Œuvre", "Café",
  "İsim", "İSTANBUL", "Straße", "STRASSE", "ẞ", "ΟΔΟΣ", "ΟΔΟΣ ΟΔΟΣ.", "Σ", "ΣΑΣ'", "ΑΣ.Β", "ʰΣ", "Ꭰ Ꮿ", "ǅ ǈ", "Ⅻ ①", "𐐀𐐁 Name",
  "😀 Name 😀", "👨‍👩‍👧 Family", "Flat ４２ / १२३ / ٤٥ / ⅔ ²", "  Tabs\tand NBSP em  ", "line sep", "zero​width﻿", "next\u0085line",
  "x".repeat(5000) + " tail", "Label: ".repeat(60), "A_b-c.d/e:f", "e-mail", "Père's  name :", "", "   ", "!!! ???",
];

const documents = {
  aadhaarLike: "Government of India\nभारत सरकार\nMeera Sample\nजन्म तिथि / DOB: 12/03/1988\nमहिला / FEMALE\n0000 1111 2222\nAddress:\n14 Invented Street, Sampletown 560000\nMobile: +91 90000 12345",
  panLike: "INCOME TAX DEPARTMENT    GOVT. OF INDIA\nPermanent Account Number Card\nABCDE0000Z\nName\nROHAN EXAMPLE\nFather's Name\nVIKRAM EXAMPLE\nDate of Birth\n01/11/1979\nSignature",
  tableForm: "EMPLOYEE JOINING FORM\nEmployee Name\tKiran Placeholder\tAge\t31\nDepartment  Quality Assurance  Grade  B2\nDate of Joining  4th July 2024  Shift  9.30 pm\nSalary  Rs. 1,25,000.50  Gender  Femle\nSkills  red, blue and pink\nOffice Email  kiran.placeholder@example.org  Website  www.example.org/team,\nEmergency Contact  98765-00000",
  labelAbove: "Registration\nFull Name\nAnita Fiction\nDate of Birth\n15 Mar 51\nCity\nSampleville\nRemarks\n\nThank you\nwrite to desk@example.net",
  tamilForm: "விண்ணப்பம்\nபெயர்: மாதிரி நபர்\nபிறந்த தேதி  02-02-2002\nNotes  From NBSP\tand tabs\nஊர்\nகற்பனை",
  mixed: "FORM\r\nName : : Asha\r\nNames  Not This\r\nDate  July 4, 1990\r\nDates: 01/01/2001\r\nFullname:Ravi Kumar\r\nAmount (250)\r\nCount  -0\r\nTiny  0.0000001\r\nHuge  1000000000000000000000\r\nPhone  12345",
};

const f = (name, caption, type, more = {}) => ({ name, caption, type, ...more });
const fields = {
  aadhaarLike: [f("name", "Name", "text"), f("dob", "DOB", "date", { aliases: ["जन्म तिथि", "Date of Birth"] }), f("gender", "Gender", "list", { options: ["Female", "Male"] }), f("address", "Address", "text", { multiline: true }), f("mobile", "Mobile", "mobile", { withCountryCode: true })],
  panLike: [f("full_name", "Name", "text"), f("father", "Father's Name", "text"), f("dob", "Date of Birth", "date", { min: "1950-01-01", max: "2010-12-31" }), f("pan", "Permanent Account Number", "text")],
  tableForm: [f("emp", "Employee Name", "text"), f("age", "Age", "wholenumber", { min: 18, max: 60 }), f("dept", "Department", "list", { options: ["Quality Assurance", "Quality", "Sales"] }), f("grade", "Grade", "text"), f("doj", "Date of Joining", "date"), f("shift", "Shift", "time"), f("salary", "Salary", "number", { min: "0" }), f("gender", "Gender", "list", { options: ["Male", "Female"] }), f("skills", "Skills", "list", { multi: true, options: ["Red", "Green", "Blue"] }), f("email", "Office Email", "email"), f("site", "Website", "url"), f("sos", "Emergency Contact", "mobile")],
  labelAbove: [f("full_name", "Full Name", "text"), f("dob", "Date of Birth", "date"), f("city", "City", "text"), f("remarks", "Remarks", "text"), f("mail", "Contact mail", "email"), f("when", "When", "date")],
  tamilForm: [f("peyar", "பெயர்", "text"), f("dob", "பிறந்த தேதி", "date"), f("ooru", "ஊர்", "text"), f("notes", "Notes", "text")],
  mixed: [f("name", "Name", "text"), f("date", "Date", "date"), f("full", "Full name", "text"), f("amount", "Amount", "number"), f("count", "Count", "number"), f("tiny", "Tiny", "number"), f("huge", "Huge", "number"), f("phone", "Phone", "mobile"), f("pic", "Photo", "file")],
};

// Invented ID cards in mixed scripts: the marks, joiners, spaces and widths a
// real reading can hold.
const idCards = {
  idTamil: "இந்திய அரசாங்கம்\nGovernment of India\nமாதிரி நபர்\nMaathiri Nabar\nபிறந்த நாள் / DOB: 05/06/1992\nஆண் / MALE\n0000 2222 4444\nVID : 0000 1111 2222 3333",
  idHindi: "भारत सरकार  GOVERNMENT OF INDIA\nकल्पित व्यक्ति\nKalpit Vyakti\nजन्म तिथि/DOB: 01/01/1990\nपुरुष/ MALE\n0000 3333 5555\nVID:0000 4444 5555 6666\nमेरा आधार, मेरी पहचान",
  idMarks: "भार\u200dत सर\u200cकार\nGovern\u00admentofIndia\nＧＯＶＥＲＮＭＥＮＴ　ＯＦ　ＩＮＤＩＡ\nOﬃce of the ﬂag\n\u00a0ஆண்\u00a0/\u00a0MALE\u00a0\nDOB\uff1a05/06/1992\nVID\u00a0:\u00a00000\u00a01111\nபெ\u0bafர்\u0bcd = கற்பனை\n\u200b\nக்ஷ ஸ்ரீ கொ கோ கௌ\n/ MALE\n// FEMALE //\nन\u093cाम क\u094d\u200dष\ne\u0301cole E\u0301COLE İD\n𝐌𝐀𝐋𝐄 😀 / MALE\n４４４ ABC\n१२३ पता\nAB12 CD34",
  idEdges: "\ufeff  GOVERNMENT OF INDIA  \u0085\n\u2003Name\u2003\u2003Kalpit\u3000\u3000Vyakti\nGender\u200b:\u200bMALE\nLine\u2028Break  DOB : 1992\u202f\n\u0085\nAddress :: 12, Invented Road\n" + "L".repeat(40) + "\n" + "L".repeat(41) + "\n" + "ஆ".repeat(40) + "\n" + "😀".repeat(20) + "a\n" + "k".repeat(61) + ": tail\nஆண்  MALE\t\tபெண்",
};
const cardFields = [
  f("name", "Name", "text"), f("gender", "Gender", "list", { options: ["Male", "Female", "Transgender"] }), f("dob", "Date of Birth", "date", { aliases: ["DOB", "பிறந்த நாள்", "जन्म तिथि"] }), f("vid", "VID", "text"), f("address", "Address", "text"), f("peyar", "பெயர்", "text"), f("naam", "नाम", "text"), f("sex", "Sex", "list", { aliases: ["ஆண்"], options: ["Male", "Female"] }),
];
for (const [key, text] of Object.entries(idCards)) { documents[key] = text; fields[key] = cardFields; }

// The Gender field of the web's Aadhaar form, over invented cards with no
// "Gender" label.
const gender = { name: "gender", caption: "Gender", type: "list", multi: false, options: ["Male", "Female", "Transgender"] };
const aadhaarFields = [f("name", "Name", "text"), gender, f("dob", "Date of Birth", "date", { aliases: ["DOB"] }), f("address", "Address", "text", { multiline: true }), f("po", "PO", "text"), f("mobile", "Mobile", "mobile")];
const head = "Government of India\nTo\nKalpit Vyakti\n";
const genderCards = {
  gSlash: head + "DOB: 03/04/1999\n/MALE\n0000 1111 2222",
  gPlain: head + "DOB: 03/04/1999\nMALE\n0000 1111 2222",
  gFemale: head + "DOB: 03/04/1999\nFEMALE",
  gTrans: head + "DOB: 03/04/1999\n/ TRANSGENDER",
  gTwo: head + "Male Female",
  gSlashAndWord: head + "/MALE\nHostel for Female students",
  gBoth: head + "Male/Female",
  gTamil: "இந்திய அரசாங்கம்\nGovernment of India\nகற்பனை நபர்\nபிறந்த நாள்/DOB: 03/04/1999\nஆண்/ MALE\n0000 2222 4444",
  gHindi: "भारत सरकार  Government of India\nकल्पित व्यक्ति\nजन्म तिथि/DOB: ०३/०४/१९९९\nमहिला/ FEMALE\n0000 3333 5555",
  gOdd: "Government\u00a0of India\n\u00a0/\u00a0MALE\u00a0\nDOB\uff1a03/04/1999\nMale\u0301\nFe\u200dmale",
  gCard: "Government of India\nTo\nKalpit Vyakti\nS/O Invented,\n12,\nMain Road,\nVTC: Kil Nagar,\nPO: Kil Post,\nPIN Code: 000000,\nMobile: 9000012345  Aadhaar is proof\nDOB: 03/04/1999  MALE\nAddress:  .的\n12 Main Road, Kil Nagar\nPO: Kil Post\n6QRuGML)\nSignature\n0000 5432 1098",
  gAddress: "Address:\nS/O Invented, 3/1, Mel Road,\nKil Post, PO: Kundah\nBridge, DIST: Invented,\nms9mem/DOB: 03/04/1999",
};
for (const [key, text] of Object.entries(genderCards)) { documents[key] = text; fields[key] = aadhaarFields; }

const docs = Object.entries(documents).map(([key, text]) => {
  const pieces = m.piecesOf(text);
  const fp = m.fingerprintOf(pieces);
  const result = m.mapDocumentToFields(text, fields[key]);
  const choice = {};
  for (const hit of result.matches) {
    const p = pieces.find((x) => x.text === hit.found);
    if (p) choice[hit.name] = p;
  }
  const template = m.templateFrom(null, fp, choice);
  const shifted = "Photocopy\n" + text;
  const moved = m.piecesOf(shifted);
  const located = Object.fromEntries(Object.entries(template.map).map(([n, loc]) => [n, m.locate(moved, loc)]));
  return { key, text, fields: fields[key], rows: m.rowsOf(text), pieces, fp, result, template, shifted, located, similarity: m.similarity(fp, m.fingerprintOf(moved)) };
});

// Per card: every piece and label as hashed, similarity against every other
// card, and where locators of every piece land on every card.
const cards = Object.keys(idCards).map((key) => {
  const pieces = m.piecesOf(documents[key].trim());
  const fp = m.fingerprintOf(pieces);
  return {
    key, trimmedRows: m.rowsOf(documents[key].trim()),
    texts: pieces.flatMap((p) => [p.text, p.label]).map((t) => ({ in: t, norm: m.norm(t), words: m.words(t), hash: m.hashOf(t), label: m.looksLikeLabel(t) })),
    similar: Object.fromEntries(Object.keys(idCards).map((o) => [o, m.similarity(fp, m.fingerprintOf(m.piecesOf(documents[o])))])),
    locators: pieces.map(m.locatorOf),
    found: Object.fromEntries(Object.keys(idCards).map((o) => { const other = m.piecesOf(documents[o]); return [o, pieces.map((p) => m.locate(other, m.locatorOf(p)))]; })),
  };
});

const pieceTexts = [...new Set(Object.values(documents).flatMap((t) => m.piecesOf(t).flatMap((p) => [p.text, p.label])))];
const looks = pieceTexts.map((t) => [t, m.labelKey(t), m.shapeOf(t), m.looksGarbled(t), m.latinDigits(t)]);
// Only numbers the app can tell without libphonenumber.
const countries = ["+91 98860 12345", "Mobile 98860 12345", "098860 12345", "919886012345", "+44 7911 123456", "+1 650 253 0000", "0044 7911 123456", "no number here", "+91 12345", "९८८६० १२३४५"]
  .map((s) => [s, m.coerce({ type: "mobile" }, s)]);
const texts = ["Kil Kundah,", "A.", ".的", "ab ;:", "  x1  ", ". :", "நா.", "के,", "😀a", "12,", "x".repeat(600) + ","]
  .flatMap((s) => [[s, false, m.coerce({ type: "text" }, s)], [s, true, m.coerce({ type: "text", multiline: true }, s)]]);

// The contract's section 9 sample, as the real mapper reads it now.
const sample = "Government of India\nName  Asha Rao\nDate of Birth: 04/07/1990\nPhone: 98860 12345  Email: asha@example.com\nAddress\n12 MG Road, Bengaluru";
const sampleFields = [f("name", "Name", "text"), f("dob", "Date of Birth", "date"), f("phone", "Phone", "mobile"), f("email", "Email", "email"), f("address", "Address", "text")];
const sp = m.piecesOf(sample), sfp = m.fingerprintOf(sp), st = m.templateFrom(null, sfp, { name: sp[2], dob: sp[5], address: sp[12] });
const section9 = {
  hashes: ["Employee Code", "Date of Birth", "Name", "Government of India", "नाम", "Fullname", "ID: 12", "  A-b_c  ", "!!!"].map((s) => [s, m.hashOf(s)]),
  pieces: sp, fp: sfp, result: m.mapDocumentToFields(sample, sampleFields), template: st,
};

const numbers = ["0.0000001", "0.000001", "1000000000000000000000", "123456789012345678", "(0)", "-0", "000123", "1,2,3.40", "+5.00", "(12", "- 7", ".5", "9".repeat(400), "१२३"];
const times = ["9:30am", "12:00 p.m.", "0:05", "23.59", "13:00 am", "at 7:05PM ok", "123:45"];
const dates = ["१२/०३/१९८८", "1/2/03", "2020.2.29", "2019-02-29", "29 February 2024", "Sept 5, 2020", "5 Septober 2020", "05 07 2020", "DOB04/07/1990", "04/07/1990x", "31-04-2020", "7th  of May 2020", "May 7 90"];
const mobiles = ["(022) 2345 6789", "+91-98860-12345 ext", "00 91 98860 12345", "1234567890123456", "ph:+919886012345"];
const options = [["", ["A"]], ["a", ["", "b"]], ["Ca", ["Cat", "Car"]], ["Cax", ["Cat", "Car"]], ["Quality Assurance team", ["Quality", "Assurance"]], ["ΟΔΟΣ", ["οδος", "x"]], ["İsim", ["isim"]], ["महिला", ["महिला", "पुरुष"]]];

const out = {
  unicode: process.versions.unicode,
  strings: strings.map((s) => ({ in: s, norm: m.norm(s), words: m.words(s), hash: m.hashOf(s), label: m.looksLikeLabel(s) })),
  hashRaw: ["", "a", "1,2,3", "5629,9007199254740991", "😀"].map((s) => [s, m.hash53(s)]),
  parseNumber: numbers.map((s) => [s, m.parseNumber(s), m.parseNumber(s, true)]),
  parseTime: times.map((s) => [s, m.parseTime(s)]),
  parseDate: dates.map((s) => [s, m.parseDate(s)]),
  parseMobile: mobiles.map((s) => [s, m.parseMobile(s), m.parseMobile(s, true)]),
  matchOption: options.map(([t, o]) => [t, o, m.matchOption(t, o)]),
  documents: docs,
  cards,
  looks,
  countries,
  texts,
  section9,
};
fs.writeFileSync("test/fixtures/ocr_vectors.json", JSON.stringify(out, null, 1) + "\n");
console.log(`${out.strings.length} strings, ${docs.length} documents`);
