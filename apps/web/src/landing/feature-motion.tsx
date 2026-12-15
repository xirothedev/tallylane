"use client";

import Image from "next/image";
import { useEffect, useRef, useState } from "react";
import type { Dictionary } from "./i18n";

type FeatureMotionCopy = Pick<Dictionary["features"], "play" | "stop" | "unavailable">;

export function FeatureMotion({
  id,
  title,
  alt,
  copy,
}: {
  id: string;
  title: string;
  alt: string;
  copy: FeatureMotionCopy;
}) {
  const media = useRef<HTMLDivElement>(null);
  const [inView, setInView] = useState(false);
  const [allowAutoplay, setAllowAutoplay] = useState<boolean | null>(null);
  const [play, setPlay] = useState<boolean | null>(null);
  const [failed, setFailed] = useState(false);
  const playing = inView && (play ?? allowAutoplay ?? false) && !failed;
  const base = `/media/features/${id}`;

  useEffect(() => {
    const element = media.current;
    if (!element) return;

    const preference = window.matchMedia("(prefers-reduced-motion: reduce)");
    const updatePreference = () => setAllowAutoplay(!preference.matches);
    updatePreference();
    preference.addEventListener("change", updatePreference);

    const observer = new IntersectionObserver(
      ([entry]) => setInView(entry.isIntersecting && entry.intersectionRatio >= 0.4),
      { threshold: 0.4 },
    );
    observer.observe(element);

    return () => {
      observer.disconnect();
      preference.removeEventListener("change", updatePreference);
    };
  }, []);

  const action = playing ? copy.stop : copy.play;

  return (
    <div ref={media}>
      <div className="relative overflow-hidden rounded-(--radius-sheet) border border-(--line) bg-(--surface-muted)">
        <Image
          className="block h-auto w-full"
          src={`${base}.webp`}
          alt={alt}
          width={576}
          height={432}
          loading="lazy"
          unoptimized
        />
        {playing && (
          <Image
            className="pointer-events-none absolute inset-0 block h-auto w-full opacity-0"
            src={`${base}.gif`}
            alt=""
            width={576}
            height={432}
            loading="eager"
            unoptimized
            onLoad={(event) => event.currentTarget.classList.remove("opacity-0")}
            onError={() => setFailed(true)}
          />
        )}
      </div>
      <div className="mt-(--space-2) flex min-h-(--hit-target) flex-wrap items-center justify-between gap-x-(--space-3)">
        {allowAutoplay !== null && (
          <button
            className="button button-quiet outline-offset-(--space-1) focus-visible:outline-2 focus-visible:outline-(--accent)"
            type="button"
            aria-label={`${action} — ${title}`}
            onClick={() => {
              setFailed(false);
              setPlay(!playing);
            }}
          >
            {action}
          </button>
        )}
        {failed && <output className="text-sm text-(--muted)">{copy.unavailable}</output>}
      </div>
    </div>
  );
}
