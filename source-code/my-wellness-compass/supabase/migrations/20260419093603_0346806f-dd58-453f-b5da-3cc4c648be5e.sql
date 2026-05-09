-- Coach chat: conversations + messages + proposals
CREATE TABLE public.coach_conversations (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID NOT NULL,
  title TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE public.coach_messages (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  conversation_id UUID NOT NULL REFERENCES public.coach_conversations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('user','assistant','system')),
  content TEXT NOT NULL,
  proposals JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_coach_messages_conv ON public.coach_messages(conversation_id, created_at);
CREATE INDEX idx_coach_conv_user ON public.coach_conversations(user_id, updated_at DESC);

ALTER TABLE public.coach_conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coach_messages ENABLE ROW LEVEL SECURITY;

-- Demo-style permissive policies, matching existing tables in this project
CREATE POLICY "Demo coach conversations access" ON public.coach_conversations FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "Demo coach messages access" ON public.coach_messages FOR ALL USING (true) WITH CHECK (true);

CREATE TRIGGER update_coach_conversations_updated_at
BEFORE UPDATE ON public.coach_conversations
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();