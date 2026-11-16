import { Link } from "react-router-dom";

export function AdministrativeDisclaimerFooter() {
  return (
    <footer className="mt-16 border-t border-border bg-surface">
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-4 px-4 py-8 text-sm text-muted">
        <p className="font-semibold text-text">سند</p>
        <div className="flex flex-wrap gap-x-5 gap-y-1">
          <Link to="/privacy-mode" className="hover:text-text">
            الخصوصية والتمويه
          </Link>
        </div>
      </div>
    </footer>
  );
}
