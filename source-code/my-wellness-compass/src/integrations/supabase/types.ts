export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.5"
  }
  public: {
    Tables: {
      coach_conversations: {
        Row: {
          created_at: string
          id: string
          title: string | null
          updated_at: string
          user_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          title?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          title?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      coach_messages: {
        Row: {
          content: string
          conversation_id: string
          created_at: string
          id: string
          proposals: Json | null
          role: string
          user_id: string
        }
        Insert: {
          content: string
          conversation_id: string
          created_at?: string
          id?: string
          proposals?: Json | null
          role: string
          user_id: string
        }
        Update: {
          content?: string
          conversation_id?: string
          created_at?: string
          id?: string
          proposals?: Json | null
          role?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "coach_messages_conversation_id_fkey"
            columns: ["conversation_id"]
            isOneToOne: false
            referencedRelation: "coach_conversations"
            referencedColumns: ["id"]
          },
        ]
      }
      cycle_entries: {
        Row: {
          created_at: string
          cycle_length: number | null
          end_date: string | null
          id: string
          notes: string | null
          start_date: string
          updated_at: string
          user_id: string
        }
        Insert: {
          created_at?: string
          cycle_length?: number | null
          end_date?: string | null
          id?: string
          notes?: string | null
          start_date: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          cycle_length?: number | null
          end_date?: string | null
          id?: string
          notes?: string | null
          start_date?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      daily_logs: {
        Row: {
          created_at: string
          id: string
          log_date: string
          mindfulness_minutes: number | null
          notes: string | null
          updated_at: string
          user_id: string
          water_glasses: number | null
        }
        Insert: {
          created_at?: string
          id?: string
          log_date?: string
          mindfulness_minutes?: number | null
          notes?: string | null
          updated_at?: string
          user_id: string
          water_glasses?: number | null
        }
        Update: {
          created_at?: string
          id?: string
          log_date?: string
          mindfulness_minutes?: number | null
          notes?: string | null
          updated_at?: string
          user_id?: string
          water_glasses?: number | null
        }
        Relationships: []
      }
      energy_logs: {
        Row: {
          created_at: string
          cycle_day: number | null
          cycle_week: number | null
          evening_energy: number | null
          id: string
          log_date: string
          morning_energy: number | null
          note: string | null
          updated_at: string
          user_id: string
        }
        Insert: {
          created_at?: string
          cycle_day?: number | null
          cycle_week?: number | null
          evening_energy?: number | null
          id?: string
          log_date?: string
          morning_energy?: number | null
          note?: string | null
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          cycle_day?: number | null
          cycle_week?: number | null
          evening_energy?: number | null
          id?: string
          log_date?: string
          morning_energy?: number | null
          note?: string | null
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      high_energy_events: {
        Row: {
          context_snapshot: Json | null
          created_at: string
          cycle_day: number | null
          cycle_phase: string | null
          cycle_week: number | null
          event_date: string
          id: string
          intent: string | null
          is_office_day: boolean | null
          is_weekend: boolean | null
          morning_energy: number | null
          source: string
          triggered_at: string
          user_id: string
        }
        Insert: {
          context_snapshot?: Json | null
          created_at?: string
          cycle_day?: number | null
          cycle_phase?: string | null
          cycle_week?: number | null
          event_date?: string
          id?: string
          intent?: string | null
          is_office_day?: boolean | null
          is_weekend?: boolean | null
          morning_energy?: number | null
          source: string
          triggered_at?: string
          user_id: string
        }
        Update: {
          context_snapshot?: Json | null
          created_at?: string
          cycle_day?: number | null
          cycle_phase?: string | null
          cycle_week?: number | null
          event_date?: string
          id?: string
          intent?: string | null
          is_office_day?: boolean | null
          is_weekend?: boolean | null
          morning_energy?: number | null
          source?: string
          triggered_at?: string
          user_id?: string
        }
        Relationships: []
      }
      meals: {
        Row: {
          calories: number | null
          carbs_g: number | null
          created_at: string
          description: string | null
          fat_g: number | null
          fiber_g: number | null
          food_items: Json | null
          id: string
          image_url: string | null
          log_date: string
          meal_type: string
          protein_g: number | null
          sugar_g: number | null
          user_id: string
        }
        Insert: {
          calories?: number | null
          carbs_g?: number | null
          created_at?: string
          description?: string | null
          fat_g?: number | null
          fiber_g?: number | null
          food_items?: Json | null
          id?: string
          image_url?: string | null
          log_date?: string
          meal_type: string
          protein_g?: number | null
          sugar_g?: number | null
          user_id: string
        }
        Update: {
          calories?: number | null
          carbs_g?: number | null
          created_at?: string
          description?: string | null
          fat_g?: number | null
          fiber_g?: number | null
          food_items?: Json | null
          id?: string
          image_url?: string | null
          log_date?: string
          meal_type?: string
          protein_g?: number | null
          sugar_g?: number | null
          user_id?: string
        }
        Relationships: []
      }
      overstim_events: {
        Row: {
          context_snapshot: Json | null
          created_at: string
          cycle_day: number | null
          cycle_phase: string | null
          cycle_week: number | null
          event_date: string
          id: string
          inferred_reason: string | null
          inferred_tags: Json | null
          is_office_day: boolean | null
          is_weekend: boolean | null
          morning_energy: number | null
          source: string
          triggered_at: string
          user_id: string
        }
        Insert: {
          context_snapshot?: Json | null
          created_at?: string
          cycle_day?: number | null
          cycle_phase?: string | null
          cycle_week?: number | null
          event_date?: string
          id?: string
          inferred_reason?: string | null
          inferred_tags?: Json | null
          is_office_day?: boolean | null
          is_weekend?: boolean | null
          morning_energy?: number | null
          source: string
          triggered_at?: string
          user_id: string
        }
        Update: {
          context_snapshot?: Json | null
          created_at?: string
          cycle_day?: number | null
          cycle_phase?: string | null
          cycle_week?: number | null
          event_date?: string
          id?: string
          inferred_reason?: string | null
          inferred_tags?: Json | null
          is_office_day?: boolean | null
          is_weekend?: boolean | null
          morning_energy?: number | null
          source?: string
          triggered_at?: string
          user_id?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          activity_level: string | null
          age: number | null
          bedtime: string | null
          city: string | null
          created_at: string
          daily_water_goal: number | null
          display_name: string | null
          height_cm: number | null
          id: string
          latitude: number | null
          longitude: number | null
          office_days: Json
          salon_interval_days: number | null
          updated_at: string
          user_id: string
          water_reminder_interval_minutes: number | null
          weight_kg: number | null
        }
        Insert: {
          activity_level?: string | null
          age?: number | null
          bedtime?: string | null
          city?: string | null
          created_at?: string
          daily_water_goal?: number | null
          display_name?: string | null
          height_cm?: number | null
          id?: string
          latitude?: number | null
          longitude?: number | null
          office_days?: Json
          salon_interval_days?: number | null
          updated_at?: string
          user_id: string
          water_reminder_interval_minutes?: number | null
          weight_kg?: number | null
        }
        Update: {
          activity_level?: string | null
          age?: number | null
          bedtime?: string | null
          city?: string | null
          created_at?: string
          daily_water_goal?: number | null
          display_name?: string | null
          height_cm?: number | null
          id?: string
          latitude?: number | null
          longitude?: number | null
          office_days?: Json
          salon_interval_days?: number | null
          updated_at?: string
          user_id?: string
          water_reminder_interval_minutes?: number | null
          weight_kg?: number | null
        }
        Relationships: []
      }
      reflections: {
        Row: {
          answers: Json
          created_at: string
          id: string
          kind: string
          period_start: string
          updated_at: string
          user_id: string
        }
        Insert: {
          answers?: Json
          created_at?: string
          id?: string
          kind: string
          period_start: string
          updated_at?: string
          user_id: string
        }
        Update: {
          answers?: Json
          created_at?: string
          id?: string
          kind?: string
          period_start?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: []
      }
      salon_visits: {
        Row: {
          created_at: string
          id: string
          notes: string | null
          user_id: string
          visited_at: string
        }
        Insert: {
          created_at?: string
          id?: string
          notes?: string | null
          user_id: string
          visited_at?: string
        }
        Update: {
          created_at?: string
          id?: string
          notes?: string | null
          user_id?: string
          visited_at?: string
        }
        Relationships: []
      }
      seed_logs: {
        Row: {
          created_at: string
          id: string
          log_date: string
          phase: string | null
          seeds_consumed: Json
          user_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          log_date?: string
          phase?: string | null
          seeds_consumed?: Json
          user_id: string
        }
        Update: {
          created_at?: string
          id?: string
          log_date?: string
          phase?: string | null
          seeds_consumed?: Json
          user_id?: string
        }
        Relationships: []
      }
      weekly_updates: {
        Row: {
          blockers: string | null
          created_at: string
          id: string
          next_week: string | null
          produced: string | null
          updated_at: string
          user_id: string
          week_start: string
        }
        Insert: {
          blockers?: string | null
          created_at?: string
          id?: string
          next_week?: string | null
          produced?: string | null
          updated_at?: string
          user_id: string
          week_start: string
        }
        Update: {
          blockers?: string | null
          created_at?: string
          id?: string
          next_week?: string | null
          produced?: string | null
          updated_at?: string
          user_id?: string
          week_start?: string
        }
        Relationships: []
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      [_ in never]: never
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
