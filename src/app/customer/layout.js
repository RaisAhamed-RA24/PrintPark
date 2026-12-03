import { Suspense } from "react";
import RoleGate from "@/components/RoleGate";

export default function CustomerLayout({ children }) {
  return (
    <Suspense fallback={<p className="p-8 text-muted">Loading...</p>}>
      <RoleGate role="customer" label="Customer area">{children}</RoleGate>
    </Suspense>
  );
}