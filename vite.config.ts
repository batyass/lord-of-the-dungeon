import { cloudflare } from '@cloudflare/vite-plugin'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  // GitHub Pages project sites are served from /<repo>/, so the Pages build
  // sets VITE_BASE. Everywhere else the site is served from the root.
  base: process.env.VITE_BASE || '/',
  plugins: [react(), tailwindcss(), cloudflare()],
  server: { port: 5366, strictPort: false },
})
