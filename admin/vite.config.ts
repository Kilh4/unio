import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";

// Relative base so the build works from any sub-path (GitHub Pages serves it under /unio/).
export default defineConfig({
  base: "./",
  plugins: [react(), tailwindcss()],
});
