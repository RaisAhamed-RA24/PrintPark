"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

const HOME = { customer: "/customer", printer: "/printer", admin: "/admin" };

export default function AuthLinks({ variant = "bar" }) {
  const router = useRouter();
  const [state, setState] = useState({ loading: true, loggedIn: false, role: null });

  useEffect(() => {
    const supabase = createClient();
    let active = true;

    async function load(session) {
      if (!session) {
        if (active) setState({ loading: false, loggedIn: false, role: null });
        return;
      }
      const { data } = await supabase
        .from("profiles")
        .select("role")
        .eq("id", session.user.id)
        .single();
      if (active) setState({ loading: false, loggedIn: true, role: data?.role ?? null });
    }

    supabase.auth.getSession().then(({ data }) => load(data.session));
    const { data: sub } = supabase.auth.onAuthStateChange((_event, session) => {
      setTimeout(() => load(session), 0);
    });

    return () => {
      active = false;
      sub.subscription.unsubscribe();
    };
  }, []);

  async function logout() {
    await createClient().auth.signOut();
    router.push("/");
    router.refresh();
  }

  if (state.loading) return null;

  const accountHref = HOME[state.role] ?? "/";

  if (variant === "menu") {
    return state.loggedIn ? (
      <>
        <Link href={accountHref} className="block rounded-lg px-3 py-2 text-sm hover:bg-paper">
          My account
        </Link>
        <button onClick={logout} className="block w-full rounded-lg px-3 py-2 text-left text-sm hover:bg-paper">
          Log out
        </button>
      </>
    ) : (
      <Link href="/login" className="block rounded-lg px-3 py-2 text-sm hover:bg-paper">
        Log in
      </Link>
    );
  }

  return (
    <div className="hidden items-center gap-2 md:flex">
      {state.loggedIn ? (
        <>
          <Link
            href={accountHref}
            className="rounded-[10px] border border-line bg-card px-4 py-2 text-sm font-semibold"
          >
            My account
          </Link>
          <button onClick={logout} className="px-2 text-sm font-semibold text-muted hover:text-fg">
            Log out
          </button>
        </>
      ) : (
        <Link
          href="/login"
          className="rounded-[10px] border border-line bg-card px-4 py-2 text-sm font-semibold"
        >
          Log in
        </Link>
      )}
    </div>
  );
}