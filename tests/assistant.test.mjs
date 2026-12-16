import { test } from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import Anthropic from "@anthropic-ai/sdk";
import {
  openRouterClient,
  assistantAnswer,
  assistantData,
  assistantRequest,
} from "../shared/utils/assistant.ts";

const dashboard = {
  today: "2026-12-10",
  reporting: "EUR",
  money: { revenue: null, profit: 5, runway: null, cash: 999 },
  sales: { mrr: null, customers: 2, openLeads: 1 },
  portfolio: [{ id: "secret-id", name: "X", health: "good", reasons: [] }],
  goals: [{ id: "g", title: "Qëllimi", owner: "Emri", progress: 40 }],
  priorities: [{ title: "T", detail: "D", to: "/risks" }],
};

test("only the chosen fields are sent to the AI", () => {
  const sent = JSON.stringify(assistantData({ ...dashboard, salaries: [123] }));
  assert.doesNotMatch(sent, /secret-id|salaries|Emri|999|\/risks/);
  assert.match(sent, /"teArdhuratKeteVit":null/);
  assert.match(sent, /Në rregull/);
});

test("a refusal or an empty reply is not shown as an answer", () => {
  assert.equal(assistantAnswer({ stop_reason: "refusal", content: [] }), null);
  assert.equal(assistantAnswer({ stop_reason: "end_turn", content: [] }), null);
  assert.deepEqual(
    assistantAnswer({
      stop_reason: "max_tokens",
      content: [{ type: "thinking" }, { type: "text", text: " po " }],
    }),
    { text: "po", truncated: true },
  );
});

// The real SDK against a local stand-in: checks what goes over the wire and
// that a streamed reply is read back. No request leaves this machine.
test("the SDK sends the request and reads the streamed answer", async () => {
  let sent;
  const events = [
    [
      "message_start",
      {
        message: {
          id: "msg_1",
          type: "message",
          role: "assistant",
          model: "openai/gpt-6-luna",
          content: [],
          stop_reason: null,
          usage: { input_tokens: 10, output_tokens: 1 },
        },
      },
    ],
    [
      "content_block_start",
      { index: 0, content_block: { type: "text", text: "" } },
    ],
    [
      "content_block_delta",
      { index: 0, delta: { type: "text_delta", text: "Përgjigjja" } },
    ],
    ["content_block_stop", { index: 0 }],
    [
      "message_delta",
      { delta: { stop_reason: "end_turn" }, usage: { output_tokens: 4 } },
    ],
    ["message_stop", {}],
  ];
  const server = createServer((req, res) => {
    let body = "";
    req.on("data", (chunk) => (body += chunk));
    req.on("end", () => {
      sent = { url: req.url, headers: req.headers, body: JSON.parse(body) };
      res.writeHead(200, { "content-type": "text/event-stream" });
      for (const [type, data] of events)
        res.write(
          `event: ${type}\ndata: ${JSON.stringify({ type, ...data })}\n\n`,
        );
      res.end();
    });
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  try {
    const client = new Anthropic({
      ...openRouterClient("or-key"),
      baseURL: `http://127.0.0.1:${server.address().port}/api`,
      maxRetries: 0,
    });
    const message = await client.messages
      .stream(assistantRequest(assistantData(dashboard), "Pyetja?"))
      .finalMessage();
    assert.deepEqual(assistantAnswer(message), {
      text: "Përgjigjja",
      truncated: false,
    });
    assert.equal(openRouterClient("k").baseURL, "https://openrouter.ai/api");
    assert.equal(sent.url, "/api/v1/messages");
    assert.equal(sent.headers.authorization, "Bearer or-key");
    assert.equal(sent.headers["x-api-key"], undefined);
    assert.equal(sent.body.model, "openai/gpt-6-luna");
    assert.equal(assistantRequest({}, "x", "a/b").model, "a/b");
    assert.equal(sent.body.tools, undefined);
    assert.equal(sent.body.messages[0].content[1].text, "Pyetja?");
  } finally {
    server.close();
  }
});

test("a follow-up question carries the earlier turns, data once", () => {
  const request = assistantRequest({ x: 1 }, "e treta", "m", [
    { question: "e para", answer: "A1" },
    { question: "e dyta", answer: "A2" },
  ]);
  assert.deepEqual(
    request.messages.map((m) => m.role),
    ["user", "assistant", "user", "assistant", "user"],
  );
  assert.equal(request.messages[0].content.length, 2);
  assert.equal(request.messages[4].content[0].text, "e treta");
  assert.equal(JSON.stringify(request.messages).match(/te_dhenat>/g).length, 2);
});

test("the team data never includes costs", () => {
  const sent = JSON.stringify(
    assistantData(dashboard, {
      people: [
        {
          name: "Ana",
          openTasks: 1,
          weeks: [{ availableHours: 40, plannedHours: 8, state: "under" }],
          skills: [{ name: "Vue", level: 4 }],
          monthlyCost: 4321,
        },
      ],
      costs: [{ monthly_cost: 4321 }],
      projects: [{ id: "p", name: "X" }],
      risks: { unassigned: [{ number: 7, title: "Backup", projectId: "p" }] },
    }),
  );
  assert.match(sent, /Vue 4\/5/);
  assert.match(sent, /#7 Backup/);
  assert.doesNotMatch(sent, /4321/);
});

import {
  invoiceSummary,
  parseRiskProposals,
  riskRegisterSummary,
} from "../shared/utils/assistant.ts";

const projects = [{ id: "p1", name: "Framic" }];

test("open invoices show what is left and how late, without free text", () => {
  const summary = invoiceSummary(
    [
      {
        kind: "revenue",
        stage: "invoiced",
        amount: 2150,
        currency: "EUR",
        entry_date: "2026-12-01",
        due_date: "2026-12-05",
        paid_on: null,
        counterparty: "Alpina AG",
        invoice_number: "2026-021",
        project_id: "p1",
        payments: [{ amount: 860, paid_on: "2026-12-11" }],
        description: "NUK DUHET TË SHKOJË",
      },
      {
        kind: "cost",
        stage: "invoiced",
        amount: "100.10",
        currency: "EUR",
        entry_date: "2026-12-02",
        due_date: null,
        paid_on: null,
        counterparty: "Hosting",
        invoice_number: null,
        project_id: null,
      },
      {
        kind: "revenue",
        stage: "paid",
        amount: 50,
        currency: "EUR",
        entry_date: "2026-11-01",
        due_date: null,
        paid_on: "2026-12-01",
        counterparty: "X",
        invoice_number: null,
        project_id: null,
      },
    ],
    projects,
    "2026-12-11",
  );
  assert.equal(summary.teHapura[0].mbetur, 1290);
  assert.equal(summary.teHapura[0].ditePasAfatit, 6);
  assert.equal(summary.teHapura[0].projekti, "Framic");
  assert.deepEqual(summary.mbeturPerTuArketuar, { EUR: 1290 });
  assert.deepEqual(summary.mbeturPerTuPaguar, { EUR: 100.1 });
  assert.equal(summary.tePaguaraNe60DiteteFundit, 1);
  assert.doesNotMatch(JSON.stringify(summary), /NUK DUHET/);
});

test("the register sent to the AI has open risks only, by name", () => {
  const list = riskRegisterSummary(
    [
      {
        title: "A",
        category: "technical",
        status: "open",
        probability: 4,
        impact: 5,
        mitigation: "M",
        review_on: null,
        owner_id: "u1",
        project_id: "p1",
      },
      {
        title: "Mbyllur",
        category: "technical",
        status: "closed",
        probability: 5,
        impact: 5,
        mitigation: null,
        review_on: null,
        owner_id: null,
        project_id: null,
      },
    ],
    { u1: "Lumbardh" },
    projects,
  );
  assert.equal(list.length, 1);
  assert.equal(list[0].pergjegjesi, "Lumbardh");
  assert.equal(list[0].niveli, "Kritik");
  assert.doesNotMatch(JSON.stringify(list), /u1|p1/);
});

test("risk proposals keep only well-formed, new, reasoned risks", () => {
  const reply = `Ja lista:
\`\`\`json
[
 {"title":"Ngarkesë e tepërt te Tigrani","category":"resource","description":"d","probability":4,"impact":3,"mitigation":"m","reason":"110% [Ekipi]","project":"framic"},
 {"title":"Rrezik pa arsye","category":"technical","probability":3,"impact":3,"reason":""},
 {"title":"Kategori e gabuar","category":"magic","probability":3,"impact":3,"reason":"r"},
 {"title":"Gjasa jashtë shkallës","category":"technical","probability":9,"impact":3,"reason":"r"},
 {"title":"  ekzistues   rrezik ","category":"technical","probability":3,"impact":3,"reason":"r"}
]
\`\`\``;
  const out = parseRiskProposals(reply, ["Ekzistues rrezik"], projects);
  assert.equal(out.length, 1);
  assert.equal(out[0].projectId, "p1");
  assert.equal(out[0].probability, 4);
  assert.deepEqual(parseRiskProposals("asgjë", [], projects), []);
  assert.deepEqual(parseRiskProposals("[ jo json", [], projects), []);
});

import {
  assignmentData,
  parseAssignmentProposals,
} from "../shared/utils/assistant.ts";

const task = (id, number, projectId) => ({
  id,
  number,
  title: `Detyra ${number}`,
  projectId,
  projectName: projectId === "p1" ? "Framic" : "Alpina",
  category: "development",
  priority: "high",
  estimatedHours: 8,
  dueDate: "2026-12-20",
});
const person = (id, name, projectIds, anyProject = false, free = 10) => ({
  id,
  name,
  projectIds,
  anyProject,
  skills: [{ name: "Vue", level: 4 }],
  openTasks: 2,
  weeks: [
    {
      availableHours: 40,
      plannedHours: 40 - free,
      allocationPercent: 50,
      state: "ok",
    },
  ],
});

test("only project members are offered for a task, and ids never leave", () => {
  const { data, index } = assignmentData(
    [task("t1", 10, "p1")],
    [
      person("u1", "Tigran", ["p1"]),
      person("u2", "Dikush", ["p2"]),
      person("u3", "Naim", [], true),
    ],
    [{ project_id: "p1", skill: "Vue", min_level: 3 }],
    "2026-12-15",
  );
  const sent = JSON.stringify(data);
  assert.match(sent, /Tigran/);
  assert.match(sent, /Naim/);
  assert.doesNotMatch(sent, /Dikush|"t1"|"u1"|"u2"/);
  assert.equal(data.Detyrat[0].kandidatet.length, 2);
  assert.equal(data.Detyrat[0].kandidatet[0].oreTeLiraKeteJave, 10);
  assert.equal(index.get("D1").candidates.size, 2);
});

test("assignment proposals keep only real tasks and real candidates", () => {
  const { index } = assignmentData(
    [task("t1", 10, "p1"), task("t2", 11, "p2")],
    [person("u1", "Tigran", ["p1"]), person("u2", "Dikush", ["p2"])],
    [],
    "2026-12-15",
  );
  const reply = `\`\`\`json
[
 {"task":"D1","person":"P1","reason":"Ka 10 orë të lira."},
 {"task":"D2","person":"P1","reason":"Tigran s'është kandidat i kësaj detyre."},
 {"task":"D2","person":null,"reason":"Askush nuk është i përshtatshëm."},
 {"task":"D9","person":"P1","reason":"Detyrë që nuk ekziston."},
 {"task":"D1","person":"P1","reason":"Përsëritje."},
 {"task":"D2","person":"P1","reason":""}
]
\`\`\``;
  const out = parseAssignmentProposals(reply, index);
  assert.equal(out.length, 2);
  assert.deepEqual(
    out.map((p) => [p.taskId, p.personId]),
    [
      ["t1", "u1"],
      ["t2", null],
    ],
  );
  assert.deepEqual(parseAssignmentProposals("asgjë", index), []);
});
