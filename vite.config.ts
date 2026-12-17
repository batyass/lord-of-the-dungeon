import { cloudflare } from '@cloudflare/vite-plugin'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  // The showcase is a GitHub Pages project site served from the
  // /lord-of-the-dungeon-site/ subpath, so the published build sets VITE_BASE
  // to that path. VITE_BASE still allows another host.
  base: process.env.VITE_BASE || '/',
  plugins: [react(), tailwindcss(), cloudflare()],
  server: { port: 5366, strictPort: false },
})
