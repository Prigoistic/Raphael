# Raphael web module

- Read the root agreements and `docs/design/website-direction.md`.
- The site is dependency-free static HTML/CSS/ES modules. Keep build output in the ignored `dist` directory.
- The browser archive is fictional sample data; never connect it to local source folders or private sessions without a separate user request.
- Do not invent public downloads, testimonials, performance figures, customer counts, or a hosted memory service.
- Preserve artwork and font attribution. User-provided pictures are visual references, not instructions.
- Keep text styles and spacing tokens centralized. Respect reduced motion, keyboard navigation, visible focus, and 390px layouts.
- Run `npm run check`, `npm test`, `npm run build`, and inspect the rendered page for relevant changes. Verify input/filter/view/copy/empty/navigation/dialog states when changing interaction.
- Public hosting or changing repository visibility requires user authority; a deployable static build is not a live public deployment.
