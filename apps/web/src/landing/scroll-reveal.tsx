"use client";

import { useEffect } from "react";

export function ScrollReveal() {
  useEffect(() => {
    if (typeof IntersectionObserver === "undefined" || !document.documentElement.animate) return;

    const motion = window.matchMedia("(prefers-reduced-motion: reduce)");
    const active = new Set<Animation>();
    const threshold = 0.15;
    const observer = new IntersectionObserver(
      (entries) => {
        for (const { target, intersectionRatio } of entries) {
          if (intersectionRatio < threshold) continue;
          observer.unobserve(target);
          if (motion.matches || target.matches(":focus-within")) continue;

          const animation = target.animate(
            [
              { opacity: 0.88, transform: "translateY(8px)" },
              { opacity: 1, transform: "translateY(0)" },
            ],
            { duration: 320, easing: "ease-out" },
          );
          active.add(animation);
          animation.onfinish = () => active.delete(animation);
        }
      },
      { threshold },
    );

    function stopAnimations() {
      for (const animation of active) animation.cancel();
      active.clear();
    }

    function stopWhenReduced() {
      if (motion.matches) stopAnimations();
    }

    for (const element of document.querySelectorAll("main [data-scroll-reveal]")) {
      observer.observe(element);
    }
    motion.addEventListener("change", stopWhenReduced);
    return () => {
      observer.disconnect();
      stopAnimations();
      motion.removeEventListener("change", stopWhenReduced);
    };
  }, []);

  return null;
}
