// Infer a likely reason for an overstimulation event using context from the
// user's day (cycle phase, energy, todos, weekday, weather etc.). Returns a
// short human-readable reason + a few categorical tags for pattern-finding.

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const AI_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) {
      return new Response(JSON.stringify({ error: "API key not configured" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { context } = (await req.json()) as { context?: Record<string, unknown> };

    const system = `You are a wellness pattern-finder. Given a snapshot of someone's day and HOW they triggered freeze mode, infer a short, empathetic guess about WHY they likely felt overstimulated. Be specific to the data — don't generalise.

Return via the tool. Keep "reason" to ONE sentence (max 18 words), warm, second-person ("You may have..."). Pick 1–4 tags from: office_commute, weekend_overload, low_energy, cycle_sensitive (luteal/menstrual), poor_sleep, dehydration, packed_todo, social_overload, screen_fatigue, hormonal, unknown.`;

    const tools = [
      {
        type: "function",
        function: {
          name: "infer_reason",
          description: "Return the inferred reason and tags for the overstim event.",
          parameters: {
            type: "object",
            properties: {
              reason: { type: "string" },
              tags: {
                type: "array",
                items: {
                  type: "string",
                  enum: [
                    "office_commute",
                    "weekend_overload",
                    "low_energy",
                    "cycle_sensitive",
                    "poor_sleep",
                    "dehydration",
                    "packed_todo",
                    "social_overload",
                    "screen_fatigue",
                    "hormonal",
                    "unknown",
                  ],
                },
              },
            },
            required: ["reason", "tags"],
            additionalProperties: false,
          },
        },
      },
    ];

    const aiRes = await fetch(AI_URL, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: "gemini-2.5-flash",
        messages: [
          { role: "system", content: system },
          {
            role: "user",
            content: `Context (JSON):\n${JSON.stringify(context ?? {}, null, 2)}`,
          },
        ],
        tools,
        tool_choice: { type: "function", function: { name: "infer_reason" } },
      }),
    });

    if (!aiRes.ok) {
      if (aiRes.status === 429) {
        return new Response(JSON.stringify({ error: "Rate limited" }), {
          status: 429,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (aiRes.status === 402) {
        return new Response(JSON.stringify({ error: "AI credits exhausted" }), {
          status: 402,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const t = await aiRes.text();
      console.error("AI gateway error", aiRes.status, t);
      return new Response(JSON.stringify({ error: "AI gateway error" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const data = await aiRes.json();
    const call = data.choices?.[0]?.message?.tool_calls?.[0];
    let reason = "";
    let tags: string[] = [];
    if (call) {
      try {
        const args = JSON.parse(call.function?.arguments ?? "{}");
        reason = String(args.reason ?? "").trim();
        tags = Array.isArray(args.tags) ? args.tags : [];
      } catch (e) {
        console.error("parse args failed", e);
      }
    }

    if (!reason) {
      reason = "A combination of small things piled up today.";
      tags = ["unknown"];
    }

    return new Response(JSON.stringify({ reason, tags }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (e) {
    console.error("infer-overstim-reason error", e);
    return new Response(
      JSON.stringify({ error: e instanceof Error ? e.message : "Unknown error" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }
});
