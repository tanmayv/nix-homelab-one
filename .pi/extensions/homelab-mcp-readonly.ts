import { Type } from "@earendil-works/pi-ai";
import { defineTool, type ExtensionAPI } from "@earendil-works/pi-coding-agent";

const MCP_URL = "https://homelab-mcp.mundus.in/mcp";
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
		throw new Error("homelab MCP unavailable");
	}

	if (!response.ok) {
		throw new Error("homelab MCP request failed");
	}

	let payload: unknown;
	try {
		payload = await response.json();
	} catch {
		throw new Error("homelab MCP returned invalid JSON");
	}

	if (!payload || typeof payload !== "object") {
		throw new Error("homelab MCP returned invalid JSON");
	}

	const jsonrpc = payload as { error?: { message?: unknown }; result?: unknown };
	if (jsonrpc.error) {
		throw new Error(sanitizeErrorMessage(jsonrpc.error.message, "homelab MCP request failed"));
	}

	if (!jsonrpc.result || typeof jsonrpc.result !== "object") {
		throw new Error("homelab MCP returned an invalid tool result");
	}

	const toolResult = jsonrpc.result as {
		isError?: unknown;
		structuredContent?: unknown;
	};

	if (toolResult.isError === true) {
		const structured = toolResult.structuredContent;
		const message =
			structured && typeof structured === "object"
				? sanitizeErrorMessage((structured as { error?: unknown }).error, "homelab MCP tool failed")
				: "homelab MCP tool failed";
		throw new Error(message);
	}

	if (!toolResult.structuredContent || typeof toolResult.structuredContent !== "object") {
		throw new Error("homelab MCP returned an invalid tool result");
	}

	return toolResult.structuredContent as ToolStructuredResult;
}

const homelabGetStatusTool = defineTool({
	name: "homelab_get_status",
	label: "Homelab Status",
	description: "Get a safe read-only homelab status summary via the published MCP endpoint.",
	promptSnippet: "Get safe read-only homelab platform status from the published MCP endpoint.",
	promptGuidelines: [
		"Use homelab_get_status when the user asks for current homelab platform status instead of guessing.",
	],
	parameters: EMPTY_OBJECT_SCHEMA,
	async execute(_toolCallId, _params, _signal, _onUpdate, _ctx) {
		const result = await callMcpTool("get_status", {});
		const hostname = typeof result.hostname === "string" ? result.hostname : "unknown-host";
		const domain = typeof result.domain === "string" ? result.domain : "unknown-domain";
		const serviceCount = typeof result.serviceCount === "number" ? result.serviceCount : 0;
		const pendingSecretCount = typeof result.pendingSecretCount === "number" ? result.pendingSecretCount : 0;
		return {
			content: [
				{
					type: "text",
					text: `Homelab status: ${hostname} (${domain}), ${serviceCount} services, ${pendingSecretCount} pending secrets.`,
				},
			],
			details: {
				endpoint: MCP_URL,
				result,
			},
		};
	},
});

const homelabListServicesTool = defineTool({
	name: "homelab_list_services",
	label: "Homelab Services",
	description: "List published homelab services and apps via the published read-only MCP endpoint.",
	promptSnippet: "List published homelab services and apps from the read-only MCP endpoint.",
	promptGuidelines: [
		"Use homelab_list_services when the user asks what homelab apps or services are exposed.",
	],
	parameters: EMPTY_OBJECT_SCHEMA,
	async execute(_toolCallId, _params, _signal, _onUpdate, _ctx) {
		const result = await callMcpTool("list_services", {});
		const summary = result.summary && typeof result.summary === "object" ? (result.summary as JsonRecord) : {};
		const total = typeof summary.total === "number" ? summary.total : 0;
		const services = typeof summary.services === "number" ? summary.services : 0;
		const apps = typeof summary.apps === "number" ? summary.apps : 0;
		return {
			content: [
				{
					type: "text",
					text: `Homelab services: ${total} total (${services} services, ${apps} apps).`,
				},
			],
			details: {
				endpoint: MCP_URL,
				result,
			},
		};
	},
});

export default function homelabMcpReadonlyExtension(pi: ExtensionAPI) {
	pi.registerTool(homelabGetStatusTool);
	pi.registerTool(homelabListServicesTool);
}
