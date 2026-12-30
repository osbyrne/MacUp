import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import stylex from "@stylexjs/unplugin";

export default defineConfig({
  base: "/macup/",
  plugins: [
    stylex.vite({
      useCSSLayers: true,
    }),
    react(),
  ],
  build: {
    outDir: "dist/macup",
    emptyOutDir: true,
  },
});
