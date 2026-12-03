import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export const HOME = { customer: "/customer", printer: "/printer", admin: "/admin" };

// Call on the server. Sends visitors to the right place if they are
// logged out or have the wrong role for this area.
export async function requireRole(role) {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  const userId = data?.claims?.sub;
  if (!userId) redirect("/login");

  const { data: profile } = await supabase
    .from("profiles")
    .select("role, full_name")
    .eq("id", userId)
    .single();

  if (!profile) redirect("/login");
  if (profile.role !== role) redirect(HOME[profile.role] ?? "/");
  return { userId, profile };
}