import { Suspense } from "react";
import RoleGate from "@/components/RoleGate";

export default function AdminLayout({ children }) {
  return (
    <Suspense fallback={<p className="p-8 text-muted">Loading...</p>}>
      <RoleGate role="admin" label="Admin area">{children}</RoleGate>
    </Suspense>
  );
}