# Generates the Unio app icon SVGs (light, dark, tinted). The mark matches UnioLogoMark in the design system:
# a U whose left half is solid and right half translucent, with a gold dot (a student) above the right stem.
import sys
def svg(size=1024, bg=True, variant="light"):
    # Mark geometry in a 100x100 box, centred in the icon with padding.
    grad = {"light": ("#E0124F", "#B8003C", "#7E0029"), "dark": ("#3A0A1A", "#22060F", "#120308")}[variant if variant!="tinted" else "dark"]
    bgsvg = ""
    if bg and variant != "tinted":
        bgsvg = f'''
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{grad[0]}"/><stop offset="0.55" stop-color="{grad[1]}"/><stop offset="1" stop-color="{grad[2]}"/>
    </linearGradient>
    <radialGradient id="hi" cx="0.28" cy="0.2" r="0.75">
      <stop offset="0" stop-color="#ffffff" stop-opacity="0.22"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="100" height="100" fill="url(#bg)"/>
  <rect width="100" height="100" fill="url(#hi)"/>'''
    elif variant == "tinted":
        bgsvg = '<rect width="100" height="100" fill="#000"/>'
    ink = "#ffffff" if variant != "dark" else "#FF4D7D"
    dot = "#FFC857" if variant != "tinted" else "#ffffff"
    shadow = "#5A0020" if variant != "tinted" else "#000000"
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 100 100">{bgsvg}
  <defs><filter id="lift" x="-30%" y="-30%" width="160%" height="160%">
    <feDropShadow dx="0" dy="1.6" stdDeviation="1.8" flood-color="{shadow}" flood-opacity="0.45"/></filter></defs>
  <g transform="translate(50 51) scale(0.66) translate(-50 -50)" fill="none" stroke-linecap="round" stroke-linejoin="round">
    <path d="M 76 44 L 76 54 A 26 26 0 0 1 34 74.6" stroke="{ink}" stroke-opacity="0.55" stroke-width="14"/>
    <path d="M 24 16 L 24 54 A 26 26 0 0 0 66 74.6" stroke="{ink}" stroke-width="14" filter="url(#lift)"/>
    <circle cx="76" cy="22" r="9.5" fill="{dot}" stroke="none"/>
  </g>
</svg>'''
for v in ["light","dark","tinted"]:
    open(f"icon-{v}.svg","w").write(svg(variant=v))
