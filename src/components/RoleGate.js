import Link from "next/link";
import { requireRole } from "@/lib/auth";
import LogoutButton from "./LogoutButton";

export default async function RoleGate({ role, label, children }) {
  const { profile } = await requireRole(role);

  return (
    <div className="min-h-screen">
      <div className="flex items-center gap-3 bg-ink px-5 py-3 text-sm text-[#c9d2e8]">
        <Link href="/" className="font-display font-extrabold text-white">
          PrintPark
        </Link>
        <span>{label}</span>
        <span className="ml-auto hidden sm:inline">{profile.full_name}</span>
        <LogoutButton />
      </div>
      {children}
    </div>
  );
}