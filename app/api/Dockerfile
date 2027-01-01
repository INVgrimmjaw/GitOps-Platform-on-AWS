# Base images are pinned by digest: the same source always builds on the same base.
FROM node:26-alpine@sha256:5f34ae846dc28d3666d2929d94301a3cf79ca946c36f467525ee869dfb171e33 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npm run build && npm prune --omit=dev --no-audit --no-fund

# Distroless: no shell and no package manager in the running container.
FROM gcr.io/distroless/nodejs26-debian13:nonroot@sha256:1999add58ac3e8267655ac284abb7a518edd4bc39c2d41fa77beb50844421661
WORKDIR /app
COPY --from=build /app/package.json ./
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
ARG APP_VERSION=0.0.0-dev
ARG APP_COMMIT=unknown
ENV NODE_ENV=production APP_VERSION=$APP_VERSION APP_COMMIT=$APP_COMMIT
# A numeric user lets Kubernetes prove that the container is not root.
USER 65532:65532
EXPOSE 8080 9464
CMD ["dist/server.js"]
