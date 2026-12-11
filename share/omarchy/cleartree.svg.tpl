<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Cleartree</title>
  <desc>A diff seen from the front: a dark window with a gutter down its left side beside an added line, an unchanged one and a removed one, the window and gutter each with a hard shadow.</desc>
  <!-- Cleartree's icon for Omarchy's papercraft set. Cleartree copies it to
       ~/.config/omarchy/icons/papercraft/ and keeps it there, so Omarchy draws
       it in each theme's colors, as it draws its own apps. -->
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The window; one hard shadow, as Hype's slides. -->
    <rect x="76" y="100" width="360" height="312" rx="20" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="76" y="100" width="360" height="312" rx="20" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
    <!-- The gutter. -->
    <rect x="108" y="136" width="24" height="240" rx="12" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <rect x="108" y="136" width="24" height="240" rx="12" fill="url(#main)"/>
    <!-- Added, unchanged and removed. -->
    <rect x="164" y="144" width="236" height="40" rx="20" fill="{{ green }}"/>
    <rect x="164" y="236" width="160" height="40" rx="20" fill="{{ mix icon_body foreground 40% }}"/>
    <rect x="164" y="328" width="200" height="40" rx="20" fill="{{ icon_red }}"/>
  </g>
</svg>
