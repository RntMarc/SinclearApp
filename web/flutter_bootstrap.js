{{flutter_js}}
{{flutter_build_config}}

(function () {
  const revision = window._flutter?.buildConfig?.engineRevision;
  const config = {
    // Single-threaded Skwasm avoids COEP: require-corp, preserving
    // cross-origin OpenStreetMap tiles, Spotify/YouTube embeds, and avatars.
    suppressMultithreadingWarning: true,
  };

  const selfHostedMeta = document.querySelector(
    'meta[name="beyond-self-hosted-engine"]',
  );
  if (selfHostedMeta?.content === 'true' && revision) {
    config.canvasKitBaseUrl = `/canvaskit/${revision}`;
  }

  // Intentionally omits deprecated `serviceWorkerSettings` so Flutter never
  // collides with `/sw.js` (Web Push) or triggers the 4000ms activation timeout.
  _flutter.loader.load({ config });
})();
