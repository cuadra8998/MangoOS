// MangoOS: Firefox defaults, beside Bazzite's (01-bazzite-global.js, which
// already forces hardware video decoding and turns the AI features off).
// Read by the Flatpak's org.mozilla.firefox.systemconfig extension; these
// are defaults, so a change in about:config or Settings still wins.

// Smoother, lighter drawing: video decoded on the GPU (VA-API), canvas on
// the GPU, and sharp text at fractional display scales without drawing
// every page at 2x and shrinking it.
pref("media.ffmpeg.vaapi.enabled", true);
pref("gfx.canvas.accelerated", true);
pref("widget.wayland.fractional-scale.enabled", true);

// Less disk writing (the open tabs were saved every 15 s) and less memory:
// tabs not looked at for a while are unloaded when memory runs low.
pref("browser.sessionstore.interval", 60000);
pref("browser.tabs.unloadOnLowMemory", true);

// Pages with many parts load sooner: more connections to one server.
pref("network.http.max-persistent-connections-per-server", 10);

// Nothing fetched in the background for the New Tab page (stories,
// sponsored shortcuts), and no usage reports or studies sent.
pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
pref("browser.newtabpage.activity-stream.showSponsored", false);
pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
pref("browser.newtabpage.activity-stream.telemetry", false);
pref("datareporting.healthreport.uploadEnabled", false);
pref("datareporting.policy.dataSubmissionEnabled", false);
pref("toolkit.telemetry.unified", false);
pref("app.shield.optoutstudies.enabled", false);
pref("app.normandy.enabled", false);
pref("extensions.pocket.enabled", false);

// Scrolling as on a Mac: momentum that eases out, and the page stretching
// at its ends.
pref("general.smoothScroll.msdPhysics.enabled", true);
pref("apz.overscroll.enabled", true);
