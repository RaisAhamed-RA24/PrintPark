import { Suspense } from "react";
import RoleGate from "@/components/RoleGate";

export default function PrinterLayout({ children }) {
  return (
    <Suspense fallback={<p className="p-8 text-muted">Loading...</p>}>
      <RoleGate role="printer" label="Printer area">{children}</RoleGate>
    </Suspense>
  );
}