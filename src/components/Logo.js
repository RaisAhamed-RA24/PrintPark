import Link from "next/link";

export default function Logo({ light = false }) {
  return (
    <Link
      href="/"
      className={`flex items-center gap-2 font-display text-[22px] font-extrabold tracking-tight ${
        light ? "text-white" : "text-fg"
      }`}
    >
      <span className="grid grid-cols-2 gap-[2px]" aria-hidden="true">
        <i className="block h-2 w-2 rounded-full bg-cyan" />
        <i className="block h-2 w-2 rounded-full bg-magenta" />
        <i className="block h-2 w-2 rounded-full bg-yellow" />
        <i className={`block h-2 w-2 rounded-full ${light ? "bg-white" : "bg-ink"}`} />
      </span>
      PrintPark
    </Link>
  );
}