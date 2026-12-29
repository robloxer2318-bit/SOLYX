import PublicSite from "./PublicSite";
import AccountPortal from "./AccountPortal";

export default function App() {
  const path = window.location.pathname.replace(/\\/+$/, "") || "/";
  if (path === "/account" || path.startsWith("/account/")) return <AccountPortal />;
  return <PublicSite />;
}
