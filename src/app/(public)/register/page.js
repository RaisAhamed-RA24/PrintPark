"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

const input =
  "mt-1 w-full rounded-[10px] border border-line bg-card px-3 py-2.5 text-[15px] text-fg";

export default function RegisterPage() {
  const router = useRouter();
  const [role, setRole] = useState("customer");
  const [customerType, setCustomerType] = useState("individual");
  const [form, setForm] = useState({
    fullName: "",
    phone: "",
    companyName: "",
    email: "",
    password: "",
  });
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const set = (field) => (e) => setForm({ ...form, [field]: e.target.value });

  async function onSubmit(e) {
    e.preventDefault();
    setError("");
    if (form.password.length < 8) {
      setError("Password must be at least 8 characters.");
      return;
    }
    setBusy(true);
    const supabase = createClient();
    const { data, error: signUpError } = await supabase.auth.signUp({
      email: form.email.trim(),
      password: form.password,
      options: {
        data: { role, full_name: form.fullName.trim(), phone: form.phone.trim() },
      },
    });

    if (signUpError) {
      setBusy(false);
      setError(signUpError.message);
      return;
    }
    if (!data.session) {
      setBusy(false);
      setError("Account created. Please check your email to confirm it, then log in.");
      return;
    }

    if (role === "customer") {
      const { error: profileError } = await supabase.from("customer_profiles").insert({
        user_id: data.user.id,
        customer_type: customerType,
        company_name: customerType === "business" ? form.companyName.trim() || null : null,
      });
      if (profileError) {
        setBusy(false);
        setError("Your account was created, but saving your details failed: " + profileError.message);
        return;
      }
    }

    router.push(role === "printer" ? "/printer" : "/customer");
    router.refresh();
  }

  return (
    <main className="mx-auto max-w-md px-5 py-12">
      <h1 className="font-display text-3xl font-extrabold tracking-tight">Create your account</h1>
      <p className="mt-2 text-muted">Join PrintPark as a customer or as a printer.</p>

      <div className="mt-6 grid grid-cols-2 gap-2 rounded-xl border border-line bg-card p-1">
        {[
          ["customer", "I need printing"],
          ["printer", "I am a printer"],
        ].map(([value, label]) => (
          <button
            key={value}
            type="button"
            onClick={() => setRole(value)}
            className={`rounded-lg px-3 py-2 text-sm font-semibold ${
              role === value ? "bg-brand text-white" : "text-muted"
            }`}
          >
            {label}
          </button>
        ))}
      </div>

      <form onSubmit={onSubmit} className="mt-6 space-y-4">
        {role === "customer" && (
          <label className="block text-sm font-medium">
            I am registering as
            <select
              className={input}
              value={customerType}
              onChange={(e) => setCustomerType(e.target.value)}
            >
              <option value="individual">An individual</option>
              <option value="business">A business</option>
            </select>
          </label>
        )}
        {role === "customer" && customerType === "business" && (
          <label className="block text-sm font-medium">
            Company name
            <input className={input} value={form.companyName} onChange={set("companyName")} />
          </label>
        )}
        <label className="block text-sm font-medium">
          Full name
          <input className={input} required value={form.fullName} onChange={set("fullName")} />
        </label>
        <label className="block text-sm font-medium">
          Phone
          <input className={input} type="tel" required value={form.phone} onChange={set("phone")} />
        </label>
        <label className="block text-sm font-medium">
          Email
          <input className={input} type="email" required value={form.email} onChange={set("email")} />
        </label>
        <label className="block text-sm font-medium">
          Password <span className="font-normal text-muted">(at least 8 characters)</span>
          <input
            className={input}
            type="password"
            required
            minLength={8}
            value={form.password}
            onChange={set("password")}
          />
        </label>

        {error && (
          <p role="alert" className="text-sm font-medium text-magenta">
            {error}
          </p>
        )}

        <button
          type="submit"
          disabled={busy}
          className="w-full rounded-[10px] bg-brand px-4 py-3 font-semibold text-white hover:bg-brand-dark disabled:opacity-60"
        >
          {busy ? "Creating account..." : "Create account"}
        </button>
      </form>

      <p className="mt-6 text-sm text-muted">
        Already have an account?{" "}
        <Link href="/login" className="font-semibold text-brand">
          Log in
        </Link>
      </p>
    </main>
  );
}
