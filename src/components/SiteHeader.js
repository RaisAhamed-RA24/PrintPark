import Link from "next/link";
import Logo from "./Logo";

const links = [
  { href: "/printers", label: "Find printers" },
  { href: "/how-it-works", label: "How it works" },
  { href: "/for-printers", label: "For printers" },
];

export default function SiteHeader() {
  return (
    <header className="sticky top-0 z-20 border-b border-line bg-paper">
      <div className="mx-auto flex h-16 max-w-6xl items-center gap-5 px-5">
        <Logo />

        <nav className="ml-4 hidden gap-6 text-[15px] text-muted md:flex">
          {links.map((l) => (
            <Link key={l.href} href={l.href} className="hover:text-fg">
              {l.label}
            </Link>
          ))}
        </nav>

        <div className="ml-auto flex items-center gap-2">
          <Link
            href="/login"
            className="hidden rounded-[10px] border border-line bg-card px-4 py-2 text-sm font-semibold md:inline-block"
          >
            Log in
          </Link>
          <Link
            href="/submit-enquiry"
            className="rounded-[10px] bg-brand px-4 py-2 text-sm font-semibold text-white hover:bg-brand-dark"
          >
            <span className="sm:hidden">Enquire</span>
            <span className="hidden sm:inline">Submit requirements</span>
          </Link>

          <details className="relative md:hidden">
            <summary className="cursor-pointer list-none rounded-[10px] border border-line bg-card px-3 py-2 text-sm font-semibold">
              Menu
            </summary>
            <div className="absolute right-0 mt-2 w-56 rounded-xl border border-line bg-card p-2 shadow-lg">
              {links.map((l) => (
                <Link key={l.href} href={l.href} className="block rounded-lg px-3 py-2 text-sm hover:bg-paper">
                  {l.label}
                </Link>
              ))}
              <Link href="/login" className="block rounded-lg px-3 py-2 text-sm hover:bg-paper">
                Log in
              </Link>
            </div>
          </details>
        </div>
      </div>
    </header>
  );
}