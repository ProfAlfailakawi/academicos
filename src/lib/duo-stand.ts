import { useEffect, useState } from "react";

/** iPhone Duo نصف مفتوح والمفصل أفقي: التطبيق (apple/ios/App/App/DuoStand.swift) يضع html[data-duo-stand] ويطلق «duo-stand». */
export function useDuoStand(): boolean {
  const read = () => document.documentElement.hasAttribute("data-duo-stand");
  const [on, setOn] = useState(read);
  useEffect(() => {
    const sync = () => setOn(read());
    sync();
    window.addEventListener("duo-stand", sync);
    return () => window.removeEventListener("duo-stand", sync);
  }, []);
  return on;
}
