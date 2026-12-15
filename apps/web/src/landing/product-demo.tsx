"use client";

import { useEffect, useRef, useState } from "react";
import type { Dictionary } from "./i18n";

const source = "/media/tallylane-product-demo.mp4";

export function ProductDemo({ copy }: { copy: Dictionary["demo"] }) {
  const video = useRef<HTMLVideoElement>(null);
  const [view, setView] = useState<"native" | "poster" | "unavailable">("native");

  useEffect(() => {
    const frame = requestAnimationFrame(() => {
      if (video.current?.paused) setView("poster");
    });
    return () => cancelAnimationFrame(frame);
  }, []);

  function showPlaybackError() {
    setView("unavailable");
  }

  async function play() {
    const player = video.current;
    if (!player) return;

    player.controls = true;
    player.focus();
    setView("native");

    try {
      await player.play();
    } catch {
      showPlaybackError();
    }
  }

  return (
    <figure id="video-demo" className="demo hero-demo" tabIndex={-1} aria-label={copy.title}>
      <div className="demo-frame">
        <video
          ref={video}
          className="demo-video"
          aria-label={copy.title}
          controls={view !== "poster"}
          tabIndex={view === "poster" ? -1 : undefined}
          playsInline
          preload="none"
          poster="/media/tallylane-product-demo-poster.webp"
          width={1920}
          height={1080}
          onError={showPlaybackError}
        >
          <source src={source} type="video/mp4" onError={showPlaybackError} />
          <track
            kind="captions"
            src="/media/tallylane-product-demo.vi.vtt"
            srcLang="vi"
            label={copy.captions}
          />
          <a href={source} download>
            {copy.fallback}
          </a>
        </video>
        {view === "poster" && (
          <button type="button" className="demo-play" aria-label={copy.play} onClick={play}>
            <span className="play-symbol" aria-hidden="true" />
          </button>
        )}
      </div>
      {view === "unavailable" && <output className="demo-error">{copy.unavailable}</output>}
      <figcaption className="demo-download">
        <a className="back-to-top" href={source} download>
          {copy.fallback}
        </a>
      </figcaption>
    </figure>
  );
}
