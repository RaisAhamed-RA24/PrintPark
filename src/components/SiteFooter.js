import Link from "next/link";
import Image from "next/image";
import Logo from "./Logo";

export default function SiteFooter() {
  return (
    <footer className="bg-ink py-12 text-sm text-[#b6c0d8]">
      <div className="mx-auto max-w-6xl px-5">
        <div className="flex flex-wrap justify-between gap-10">
          <div className="max-w-xs">
            <Logo light />
            <p className="mt-3">Printing and packaging marketplace.</p>
          </div>
          <div>
            <b className="mb-2 block text-white">Customers</b>
            <Link href="/printers" className="block py-0.5 hover:text-white">Find printers</Link>
            <Link href="/submit-enquiry" className="block py-0.5 hover:text-white">Submit requirements</Link>
            <Link href="/how-it-works" className="block py-0.5 hover:text-white">How it works</Link>
          </div>
          <div>
            <b className="mb-2 block text-white">Printers</b>
            <Link href="/register" className="block py-0.5 hover:text-white">Register</Link>
            <Link href="/login" className="block py-0.5 hover:text-white">Log in</Link>
          </div>
        </div>

        <div className="mt-8 flex items-center justify-center gap-0 border-t border-[#26314d] pt-6 text-[13px] font-semibold uppercase tracking-[0.08em]">
          <span>Built with</span>
          <a
  className="-ml-2"
  href="https://ra24-digiworks.netlify.app/"
            target="_blank"
            rel="noopener noreferrer"
            aria-label="RA24 DigiWorks website"
          >
            <Image src="/ra24-logo.png" alt="RA24 DigiWorks" width={693} height={304} className="h-11 w-auto" />
          </a>
        </div>
      </div>
    </footer>
  );
}