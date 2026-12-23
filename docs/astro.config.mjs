import { defineConfig } from 'astro/config';
import { fileURLToPath } from 'node:url';
import mdx from '@astrojs/mdx';
import starlight from '@astrojs/starlight';
import { unified } from '@astrojs/markdown-remark';

import {
  polipagePreset,
  enforcePageShape,
  canonicalSlugs,
  PROFILES,
} from './src/preset/index.js';
import { withTheme } from './src/preset/theme/with-theme.js';
import { rehypeInlineCodeBreaks } from './src/preset/theme/inline-code-breaks.js';

// The preset lives at docs/src/preset/. It's vendored from the
// sdk-docs-preset reference repo; see docs/src/preset/README.md.
// The `@preset` alias is what every MDX file uses to import shared
// components (e.g. `@preset/components/ApiKeyCallout.astro`) and the
// shared CSS path (`@preset/styles/poli-page.css`).
const presetRoot = fileURLToPath(new URL('./src/preset', import.meta.url));

// The pages embed the files of the repository's examples/ with `?raw`.
const examplesRoot = fileURLToPath(new URL('../examples', import.meta.url));

// The site has no home page (`/` redirects to Install), but the vendored lint
// still lists `index.mdx` as a required page. Drop it from the SDK profile here
// rather than edit the vendored preset; remove this once a preset copy no longer requires it.
PROFILES.sdk.requiredPages = PROFILES.sdk.requiredPages.filter((page) => page !== 'index.mdx');

// The page-set lint, with the SDK profile (the default).
const lint = [enforcePageShape, canonicalSlugs];

// Run `astro build` from this folder (`npm run build` in docs/): the preset
// and the lint read the pages from the working directory.
export default defineConfig({
  site: 'https://poli-page.github.io',
  base: '/sdk-ruby',
  // The site has no home page: `/` opens on Install.
  redirects: { '/': '/sdk-ruby/getting-started/install/' },
  vite: {
    resolve: {
      alias: { '@preset': presetRoot, '@examples': examplesRoot },
    },
  },
  markdown: {
    // `.mdx` pages inherit these plugins. Do not also list them on `mdx()`: a list
    // there replaces the inherited one, with Starlight's code blocks and heading links.
    // `rehypeInlineCodeBreaks` is the theme's: it keeps inline code chips whole and
    // lets a wide table scroll.
    processor: unified({ remarkPlugins: lint, rehypePlugins: [rehypeInlineCodeBreaks] }),
  },
  integrations: [
    starlight(
      withTheme(
        polipagePreset({
          language: 'ruby',
          repo: 'poli-page/sdk-ruby',
          package: { kind: 'rubygems', name: 'poli-page' },
          minRuntime: '3.2',
        }),
      ),
    ),
    // After starlight(), so Starlight uses this mdx() instead of its own.
    mdx({ optimize: true, gfm: true }),
  ],
});
