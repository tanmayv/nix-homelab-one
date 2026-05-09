import { useState } from "react";
import { Share, X } from "lucide-react";

const DISMISSED_KEY = "install-banner:dismissed";

function isIos() {
  return /iphone|ipad|ipod/i.test(navigator.userAgent);
}

function isStandalone() {
  return (window.navigator as any).standalone === true;
}

export function InstallBanner() {
  const [visible, setVisible] = useState(() => {
    if (!isIos() || isStandalone()) return false;
    try {
      return localStorage.getItem(DISMISSED_KEY) !== "1";
    } catch {
      return true;
    }
  });

  if (!visible) return null;

  const dismiss = () => {
    try { localStorage.setItem(DISMISSED_KEY, "1"); } catch {}
    setVisible(false);
  };

  return (
    <div className="fixed bottom-20 left-3 right-3 z-50 flex items-start gap-3 rounded-2xl bg-card border shadow-lg px-4 py-3">
      <Share className="h-5 w-5 text-primary shrink-0 mt-0.5" />
      <p className="text-xs text-foreground leading-relaxed flex-1">
        Tap <strong>Share</strong> then <strong>"Add to Home Screen"</strong> to install Compass as an app on your iPhone.
      </p>
      <button onClick={dismiss} className="shrink-0 text-muted-foreground hover:text-foreground" aria-label="Dismiss">
        <X className="h-4 w-4" />
      </button>
    </div>
  );
}
