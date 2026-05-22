import { Type } from "@earendil-works/pi-ai";
import { defineTool, type ExtensionAPI } from "@earendil-works/pi-coding-agent";

const MCP_URL = process.env.HOMELAB_MCP_EXTENSIONS_URL ?? "http://127.0.0.1:9092/mcp";
const EMPTY_OBJECT_SCHEMA = Type.Object({}, { additionalProperties: false });

type JsonRecord = Record<string, unknown>;

type ToolStructuredResult = {
	ok?: boolean;
	[key: string]: unknown;
};

function sanitizeErrorMessage(value: unknown, fallback: string): string {
	if (typeof value !== "string") return fallback;
	const trimmed = value.trim();
	if (!trimmed) return fallback;
	return trimmed.slice(0, 200);
}

async function callMcpTool(name: string, argumentsObject: JsonRecord): Promise<ToolStructuredResult> {
	let response: Response;
	try {
		response = await fetch(MCP_URL, {
			method: "POST",
			headers: {
				"Content-Type": "application/json",
				Accept: "application/json",
			},
			body: JSON.stringify({
				jsonrpc: "2.0",
				id: `${name}-${Date.now()}`,
				method: "tools/call",
				params: {
					name,
					arguments: argumentsObject,
				},
			}),
		});
	} catch {
		throw new Error("homelab extension MCP unavailable");
	}

	if (!response.ok) {
		throw new Error("homelab extension MCP request failed");
	}

	let payload: unknown;
	try {
		payload = await response.json();
	} catch {
		throw new Error("homelab extension MCP returned invalid JSON");
	}

	if (!payload || typeof payload !== "object") {
		throw new Error("homelab extension MCP returned invalid JSON");
	}

	const jsonrpc = payload as { error?: { message?: unknown }; result?: unknown };
	if (jsonrpc.error) {
		throw new Error(sanitizeErrorMessage(jsonrpc.error.message, "homelab extension MCP request failed"));
	}

	if (!jsonrpc.result || typeof jsonrpc.result !== "object") {
		throw new Error("homelab extension MCP returned an invalid tool result");
	}

	const toolResult = jsonrpc.result as {
		isError?: unknown;
		structuredContent?: unknown;
	};

	if (toolResult.isError === true) {
		const structured = toolResult.structuredContent;
		const message =
			structured && typeof structured === "object"
				? sanitizeErrorMessage((structured as { error?: unknown }).error, "homelab extension MCP tool failed")
				: "homelab extension MCP tool failed";
		throw new Error(message);
	}

	if (!toolResult.structuredContent || typeof toolResult.structuredContent !== "object") {
		throw new Error("homelab extension MCP returned an invalid tool result");
	}

	return toolResult.structuredContent as ToolStructuredResult;
}

function parseRequestJson(requestJson: string): JsonRecord {
	let parsed: unknown;
	try {
		parsed = JSON.parse(requestJson);
	} catch {
		throw new Error("requestJson must be valid JSON");
	}
	if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
		throw new Error("requestJson must be a JSON object");
	}
	return parsed as JsonRecord;
}

const listExtensionSourcesTool = defineTool({
	name: "homelab_list_extension_sources",
	label: "Homelab Extension Sources",
	description: "List approved extension source IDs/revisions through the local write-capable MCP facade.",
	promptSnippet: "List approved homelab extension sources via local MCP.",
	promptGuidelines: ["This is an operator/dev-only MCP facade until auth/scopes are implemented."],
	parameters: EMPTY_OBJECT_SCHEMA,
	async execute() {
		const result = await callMcpTool("list_extension_sources", {});
		return { content: [{ type: "text", text: `Extension sources: ${JSON.stringify(result.summary ?? {})}` }], details: { endpoint: MCP_URL, result } };
	},
});

const listExtensionPacksTool = defineTool({
	name: "homelab_list_extension_packs",
	label: "Homelab Extension Packs",
	description: "List approved extension packs through the local write-capable MCP facade.",
	promptSnippet: "List approved homelab extension packs via local MCP.",
	promptGuidelines: ["Use this before proposing a homelab extension instance."],
	parameters: EMPTY_OBJECT_SCHEMA,
	async execute() {
		const result = await callMcpTool("list_extension_packs", {});
		return { content: [{ type: "text", text: `Extension packs: ${JSON.stringify(result.summary ?? {})}` }], details: { endpoint: MCP_URL, result } };
	},
});

const listExtensionRequestsTool = defineTool({
	name: "homelab_list_extension_requests",
	label: "Homelab Extension Requests",
	description: "List extension proposal/request summaries through the local write-capable MCP facade.",
	promptSnippet: "List homelab extension proposals via local MCP.",
	promptGuidelines: ["This lists proposal state only; it does not deploy."],
	parameters: EMPTY_OBJECT_SCHEMA,
	async execute() {
		const result = await callMcpTool("list_extension_requests", {});
		return { content: [{ type: "text", text: `Extension requests: ${JSON.stringify(result.summary ?? {})}` }], details: { endpoint: MCP_URL, result } };
	},
});

const getExtensionRequestTool = defineTool({
	name: "homelab_get_extension_request",
	label: "Homelab Extension Request",
	description: "Get one sanitized extension request through the local write-capable MCP facade.",
	promptSnippet: "Get a homelab extension proposal by requestId via local MCP.",
	promptGuidelines: ["Returned data is sanitized and metadata-only for secrets."],
	parameters: Type.Object({ requestId: Type.String({ description: "Extension request id." }) }, { additionalProperties: false }),
	async execute(_toolCallId, params) {
		const result = await callMcpTool("get_extension_request", { requestId: params.requestId });
		return { content: [{ type: "text", text: `Extension request ${params.requestId}: ${result.ok === false ? "not ok" : "ok"}` }], details: { endpoint: MCP_URL, result } };
	},
});

const proposeExtensionInstanceTool = defineTool({
	name: "homelab_propose_extension_instance",
	label: "Propose Homelab Extension Instance",
	description: "Create or update a bounded extension instance proposal. Does not deploy.",
	promptSnippet: "Propose a bounded homelab extension instance via local MCP. This does not deploy.",
	promptGuidelines: [
		"Use only metadata; never include plaintext secrets or runtime secret paths.",
		"This tool creates/updates a proposal only. It does not deploy, restart, switch, or run shell commands.",
		"Operator/dev-only until auth/scopes are implemented.",
	],
	parameters: Type.Object(
		{
			requestJson: Type.String({ description: "JSON object matching homelab.extensionRequest/v1alpha1 ExtensionInstanceRequest." }),
		},
		{ additionalProperties: false },
	),
	async execute(_toolCallId, params) {
		const request = parseRequestJson(params.requestJson);
		const result = await callMcpTool("propose_extension_instance", request);
		const requestId = typeof result.request === "object" && result.request ? (result.request as JsonRecord).requestId : request.requestId;
		return { content: [{ type: "text", text: `Extension proposal ${String(requestId ?? "unknown")}: created/updated, not deployed.` }], details: { endpoint: MCP_URL, result } };
	},
});

const validateExtensionInstanceTool = defineTool({
	name: "homelab_validate_extension_instance",
	label: "Validate Homelab Extension Instance",
	description: "Validate an existing extension instance proposal. Does not deploy.",
	promptSnippet: "Validate a homelab extension proposal via local MCP. This does not deploy.",
	promptGuidelines: ["Validation only; no deployment or service mutation is performed."],
	parameters: Type.Object({ requestId: Type.String({ description: "Extension request id." }) }, { additionalProperties: false }),
	async execute(_toolCallId, params) {
		const result = await callMcpTool("validate_extension_instance", { requestId: params.requestId });
		return { content: [{ type: "text", text: `Extension proposal ${params.requestId}: validation ${result.ok === false ? "failed" : "passed"}.` }], details: { endpoint: MCP_URL, result } };
	},
});

export default function homelabMcpExtensionsExtension(pi: ExtensionAPI) {
	pi.registerTool(listExtensionSourcesTool);
	pi.registerTool(listExtensionPacksTool);
	pi.registerTool(listExtensionRequestsTool);
	pi.registerTool(getExtensionRequestTool);
	pi.registerTool(proposeExtensionInstanceTool);
	pi.registerTool(validateExtensionInstanceTool);
}
