FROM node:24.22.3-alpine AS build
WORKDIR /src
COPY . .
RUN npm ci && npm run asyncapi:generate && npm run check-types \
    && npm run build:extension && npm run build:webview
RUN npm prune --omit=dev --ignore-scripts \
    && mkdir -p dist/webview/licenses \
    && cp LICENSE dist/webview/licenses/Pixel-Agents-MIT.txt \
    && cp FS-Pixel-Sans-Unicode-OFL.txt dist/webview/licenses/

FROM node:24.22.3-alpine
WORKDIR /app
ENV NODE_ENV=production HOME=/tmp
COPY --from=build /src/dist ./dist
COPY --from=build /src/node_modules ./node_modules
USER node
ENTRYPOINT ["node", "dist/cli.js", "--host", "0.0.0.0", "--port", "3100", "--no-terminal"]
