export default function Home() {
  return (
    <main className="mx-auto max-w-3xl p-8">
      <h1 className="font-display text-4xl font-extrabold tracking-tight">
        PrintPark theme test
      </h1>
      <p className="mt-3 text-muted">
        If this heading is bold and modern, the background is warm off-white
        (dark navy in dark mode), and the button below is blue, the theme works.
      </p>
      <button className="mt-6 rounded-xl bg-brand px-5 py-3 font-semibold text-white hover:bg-brand-dark">
        Submit requirements
      </button>
      <div className="mt-6 flex gap-2">
        <span className="h-6 w-6 rounded-full bg-cyan" />
        <span className="h-6 w-6 rounded-full bg-magenta" />
        <span className="h-6 w-6 rounded-full bg-yellow" />
        <span className="h-6 w-6 rounded-full bg-ink" />
      </div>
    </main>
  );
}