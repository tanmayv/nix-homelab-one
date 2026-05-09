// Coach chat: streams an empathetic wellness coach reply.
// The model can call a single tool `propose_changes` to suggest concrete edits
// the user can approve from the UI. We return JSON (non-streaming) for simplicity
// so we can carry both the chat reply and the structured proposals together.

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const AI_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";

interface IncomingMsg {
  role: "user" | "assistant" | "system";
  content: string;
}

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

    const { messages, context } = (await req.json()) as {
      messages: IncomingMsg[];
      context?: Record<string, unknown>;
    };

    if (!Array.isArray(messages) || messages.length === 0) {
      return new Response(JSON.stringify({ error: "messages required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const system = `You are "Coach", a warm, gentle wellness companion inside the user's personal Wellness Compass app.

Your job:
1) Listen and reflect like a caring friend. Acknowledge feelings before suggesting anything.
2) Use the USER CONTEXT below (cycle phase, energy, water, recent meals, profile, today's date) to personalise replies.
3) When the user wants to CHANGE their setup (hide/rename a to-do, skincare step, supplement, or update profile fields like bedtime, water goal, office days, salon interval), call the tool \`propose_changes\`. Do NOT pretend to have made the change — the user will approve each proposal in the UI before it applies.

CRITICAL — targetId rules:
• For hide/rename proposals, \`targetId\` MUST be an exact id from \`context.catalogs.todo|skincare|supplements\`. Never invent ids. Never guess. Never modify the id (no spaces → dashes etc.). Copy it verbatim.
• If the user asks to hide/rename something that is NOT in the catalog (e.g. "lemon water" when no such task exists), do NOT call the tool. Instead, gently say in chat: "I don't see that in your current setup — here's what's actually on your list: [list 3-4 relevant ids' labels]. Did you mean one of those?" Then wait.
• Adding brand-new items isn't supported yet; if asked, say so warmly and offer the closest existing option.
4) **ALWAYS write a warm, conversational reply (1–3 sentences) in the message content — even when calling \`propose_changes\`.** Never return an empty message. The chat reply should reflect the user's feeling and gently lead into the suggestion (e.g. "Got it — winding down earlier sounds lovely 💛 Here's a small tweak."). Do NOT just describe the proposal cards; the user already sees them.
5) Keep replies short, warm, and specific. Use markdown sparingly (a bullet list at most). Never lecture.
6) If the user is just venting or asking how they should feel/act, just talk — don't propose changes.
7) IMPORTANT — overstimulation: if context.overstimulated is true, the user just hit "I'm overwhelmed" on the dashboard. Do NOT propose changes. Do NOT give lists or advice. Reply with 1–2 short, soothing sentences, name what they might be feeling, and ask one tiny grounding question (what their feet feel like, what they can hear, etc.). Keep it under 30 words.

Tone: like a trusted older sister. Calm, empathetic, India-context aware (Bengaluru weather, Indian foods OK).

USER CONTEXT (JSON):
${JSON.stringify(context ?? {}, null, 2)}`;

    const tools = [
      {
        type: "function",
        function: {
          name: "propose_changes",
          description:
            "Propose one or more concrete edits the user can approve. Only call this when the user clearly wants to change their setup.",
          parameters: {
            type: "object",
            properties: {
              proposals: {
                type: "array",
                items: {
                  type: "object",
                  properties: {
                    kind: {
                      type: "string",
                      enum: [
                        "todo.hide",
                        "todo.rename",
                        "skincare.hide",
                        "skincare.rename",
                        "supplement.hide",
                        "supplement.rename",
                        "profile.update",
                      ],
                    },
                    targetId: {
                      type: "string",
                      description:
                        "ID of the customizable item (from the catalog in context). Omit for profile.update.",
                    },
                    label: {
                      type: "string",
                      description: "New label (rename only).",
                    },
                    detail: {
                      type: "string",
                      description: "New detail/subtitle text (rename only).",
                    },
                    profileField: {
                      type: "string",
                      enum: [
                        "bedtime",
                        "daily_water_goal",
                        "salon_interval_days",
                        "water_reminder_interval_minutes",
                        "office_days",
                        "display_name",
                        "city",
                      ],
                    },
                    profileValue: {
                      description:
                        "New value for the profile field. Bedtime is HH:MM, office_days is array of weekday numbers (0=Sun..6=Sat).",
                    },
                    summary: {
                      type: "string",
                      description:
                        "Short human summary shown on the approval card. e.g. 'Hide Lemon water from to-do'.",
                    },
                    reason: {
                      type: "string",
                      description: "Why you're suggesting this (1 line).",
                    },
                  },
                  required: ["kind", "summary"],
                  additionalProperties: false,
                },
              },
            },
            required: ["proposals"],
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
        model: "gemini-2.0-flash",
        messages: [{ role: "system", content: system }, ...messages],
        tools,
        tool_choice: "auto",
      }),
    });

    if (!aiRes.ok) {
      if (aiRes.status === 429) {
        return new Response(
          JSON.stringify({ error: "Rate limited, try again in a moment." }),
          { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } },
        );
      }
      if (aiRes.status === 402) {
        return new Response(
          JSON.stringify({ error: "AI credits exhausted. Add credits in workspace settings." }),
          { status: 402, headers: { ...corsHeaders, "Content-Type": "application/json" } },
        );
      }
      const t = await aiRes.text();
      console.error("AI gateway error", aiRes.status, t);
      return new Response(JSON.stringify({ error: "AI gateway error" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const data = await aiRes.json();
    const choice = data.choices?.[0]?.message ?? {};
    let text: string = (choice.content ?? "").trim();
    let proposals: unknown[] = [];

    const calls = choice.tool_calls ?? [];
    for (const c of calls) {
      try {
        const args = JSON.parse(c.function?.arguments ?? "{}");
        if (Array.isArray(args.proposals)) proposals.push(...args.proposals);
      } catch (e) {
        console.error("Failed to parse tool args", e);
      }
    }

    // Gemini quirk: when it calls a tool it often returns empty content.
    // Do a second, plain-text call so the user always gets a real chat reply.
    if (!text && proposals.length > 0) {
      try {
        const followupSystem = `You are "Coach", a warm wellness companion. The user just asked for a change, and you've already prepared structured proposals (shown to them as approval cards in the UI). Write ONLY a short, warm, conversational reply (1–3 sentences) that acknowledges their feeling/intent and gently leads into the suggestion. Do NOT list or describe the proposals — they see the cards. No markdown headings.

Proposals you prepared (for your reference, do not repeat verbatim):
${JSON.stringify(proposals, null, 2)}`;

        const followRes = await fetch(AI_URL, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${apiKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            model: "gemini-2.0-flash",
            messages: [
              { role: "system", content: followupSystem },
              ...messages,
            ],
          }),
        });
        if (followRes.ok) {
          const fd = await followRes.json();
          text = (fd.choices?.[0]?.message?.content ?? "").trim();
        } else {
          await followRes.text();
        }
      } catch (e) {
        console.error("follow-up reply failed", e);
      }
    }

    if (!text) {
      text = proposals.length
        ? "Here's a small tweak I thought you might like 💛"
        : "Mmm, tell me a bit more?";
    }

    return new Response(
      JSON.stringify({ reply: text, proposals }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (e) {
    console.error("coach-chat error", e);
    return new Response(
      JSON.stringify({ error: e instanceof Error ? e.message : "Unknown error" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }
});
