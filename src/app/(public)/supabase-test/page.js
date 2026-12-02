"use client";

import { useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";

export default function SupabaseTest() {
  const [result, setResult] = useState("Checking...");

  useEffect(() => {
    async function check() {
      try {
        createClient();
        const res = await fetch(
          `${process.env.NEXT_PUBLIC_SUPABASE_URL}/auth/v1/health`,
          { headers: { apikey: process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY } }
        );
        setResult(
          res.ok
            ? `Connected to Supabase (HTTP ${res.status})`
            : `Supabase answered with an error: HTTP ${res.status}`
        );
      } catch (e) {
        setResult(`Could not connect: ${e.message}`);
      }
    }
    check();
  }, []);

  return (
    <main className="mx-auto max-w-3xl p-8">
      <h1 className="font-display text-2xl font-bold">Supabase connection test</h1>
      <p className="mt-3">{result}</p>
    </main>
  );
}