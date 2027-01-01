import PublicSite from "./PublicSite";
import AccountPortal from "./AccountPortal";

type CapacitorWindow = Window & {
  Capacitor?: {
    isNativePlatform?: () => boolean;
  };
};

export default function App() {
  const path = window.location.pathname;
  const isNativeAndroid = (window as CapacitorWindow).Capacitor?.isNativePlatform?.() === true;

  // Native Android opens the actual SOLYX application instead of the public
  // marketing page. Browser visitors keep the public website as the root route.
  if (isNativeAndroid || path === "/account" || path.startsWith("/account/")) {
    return <AccountPortal />;
  }

  return <PublicSite />;
}
