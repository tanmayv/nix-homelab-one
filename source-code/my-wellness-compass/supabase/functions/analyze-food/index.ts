const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

const AI_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";
const MODEL  = "gemini-2.5-flash";

function extractJson(raw: string): string {
  const fenced = raw.match(/```(?:json)?\s*([\s\S]*?)```/);
  if (fenced) return fenced[1].trim();
  return raw.trim().replace(/^`+|`+$/g, "").trim();
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const apiKey = Deno.env.get('GEMINI_API_KEY');
    if (!apiKey) {
      return new Response(JSON.stringify({ error: 'API key not configured' }), {
        status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' }
      });
    }

    const { mealType, description } = await req.json();
    if (!description) {
      return new Response(JSON.stringify({ error: 'Description is required' }), {
        status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' }
      });
    }

    const systemPrompt = `You are a conservative nutrition analyst specialising in Indian and Western home cooking.
Return ONLY a single valid JSON object — no markdown, no code fences, no explanation.
Use USDA/IFCT reference values. NEVER overestimate.
Reference points:
  • 1 boiled egg = ~75 cal, 6g protein
  • 1 chapati (40g) = ~100 cal, 3g protein, 18g carbs
  • 1 cup cooked dal (200g) = ~200 cal, 12g protein
  • 1 cup cooked rice (160g) = ~200 cal, 4g protein, 45g carbs
  • 30g paneer = ~80 cal, 6g protein
When in doubt, give the lower realistic estimate.`;

    const userText = `Estimate nutrition for ONE typical serving of this ${mealType ?? 'meal'}: "${description}".
Assume ONE serving for ONE adult unless a quantity is explicitly stated.
Return ONLY valid JSON. Schema: { "description": string, "calories": number, "protein": number, "carbs": number, "fat": number, "fiber": number, "sugar": number, "foodItems": string[] }`;

    const aiRes = await fetch(AI_URL, {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model: MODEL,
        messages: [
          { role: 'system', content: systemPrompt },
          { role: 'user',   content: userText },
        ],
      }),
    });

    if (!aiRes.ok) {
      const errText = await aiRes.text();
      console.error('Gemini error:', aiRes.status, errText);
      return new Response(
        JSON.stringify({ error: `Gemini returned ${aiRes.status}`, details: errText.slice(0, 300) }),
        { status: 502, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    const aiData = await aiRes.json();
    const raw = aiData.choices?.[0]?.message?.content ?? '';
    const cleaned = extractJson(raw);

    let parsed: any;
    try {
      parsed = JSON.parse(cleaned);
    } catch {
      console.error('JSON parse failed. Raw:', cleaned.slice(0, 300));
      return new Response(
        JSON.stringify({ error: 'Could not parse AI response', details: cleaned.slice(0, 200) }),
        { status: 502, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    return new Response(JSON.stringify(parsed), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' }
    });

  } catch (err) {
    console.error('Unhandled error:', err);
    return new Response(JSON.stringify({ error: 'Analysis failed', message: String(err) }), {
      status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' }
    });
  }
});
