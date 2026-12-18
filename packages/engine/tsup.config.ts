import { defineConfig } from 'tsup';

// Dual ESM + CJS output: the NestJS API runs as CommonJS; ESM keeps the package tree-shakable.
export default defineConfig({
  entry: ['src/index.ts', 'src/testing.ts'],
  format: ['esm', 'cjs'],
  dts: true,
  clean: true,
  sourcemap: true,
  target: 'es2023',
});
