{{flutter_js}}
{{flutter_build_config}}

// Everything is served from this site, never from a Google CDN: the
// privacy statement says so. Fonts are in web/fonts.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: 'canvaskit/',
    fontFallbackBaseUrl: 'fonts/',
  },
});
