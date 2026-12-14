"use client";

import { useEffect, useRef } from "react";
import { formatVnd } from "./forecast-example";

export function ForecastAmount({ amount }: { amount: number }) {
  const display = useRef<HTMLSpanElement>(null);
  const total = formatVnd(amount);

  useEffect(() => {
    const element = display.current;
    if (!element || typeof IntersectionObserver === "undefined") return;

    const motion = window.matchMedia("(prefers-reduced-motion: reduce)");
    const threshold = 0.5;
    let frame = 0;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (entry.intersectionRatio < threshold) return;
        observer.disconnect();
        if (motion.matches || amount === 0) return;

        const started = performance.now();
        const tick = (now: number) => {
          const progress = Math.min(Math.max((now - started) / 700, 0), 1);
          const value = Math.round(amount * (1 - (1 - progress) ** 3));
          element.textContent = formatVnd(value);
          if (progress < 1) frame = requestAnimationFrame(tick);
        };

        element.textContent = formatVnd(0);
        frame = requestAnimationFrame(tick);
      },
      { threshold },
    );

    function stopWhenReduced() {
      if (!motion.matches) return;
      cancelAnimationFrame(frame);
      if (display.current) display.current.textContent = total;
    }

    motion.addEventListener("change", stopWhenReduced);
    observer.observe(element);
    return () => {
      observer.disconnect();
      cancelAnimationFrame(frame);
      motion.removeEventListener("change", stopWhenReduced);
    };
  }, [amount, total]);

  return (
    <>
      <span ref={display} aria-hidden="true">
        {total}
      </span>
      <span className="sr-only">{total}</span>
    </>
  );
}
