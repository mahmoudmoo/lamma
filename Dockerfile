# The Lamma API (apps/api) as one container (LAM-46). Railway builds this file on every deploy
# (`railway up` from .github/workflows/deploy.yml); any other container host can too.
#
#   docker build -t lamma-api . && docker run -p 4000:4000 --env-file .env lamma-api
#
# Build stage: install the workspace, build the API and the packages it uses, then copy out a
# self-contained bundle (dist + production node_modules) with `pnpm deploy`.
FROM node:22-slim AS build
ENV HUSKY=0 TURBO_TELEMETRY_DISABLED=1 CI=1
WORKDIR /repo
RUN corepack enable
COPY . .
RUN pnpm install --frozen-lockfile \
  && pnpm turbo run build --filter=@lamma/api... \
  && pnpm --filter @lamma/api deploy --prod /bundle \
  && rm -rf /bundle/src /bundle/test /bundle/coverage
# /health reports the commit the deploy wrote to release-sha (absent: the package version).
RUN if [ -s release-sha ]; then echo "APP_VERSION=$(tr -dc '0-9a-f' < release-sha)" > /bundle/.env; fi

# Run stage: Node and the bundle only, as the unprivileged `node` user.
FROM node:22-slim
ENV NODE_ENV=production
WORKDIR /app
COPY --from=build --chown=node:node /bundle .
USER node
EXPOSE 4000
CMD ["node", "dist/src/main.js"]
