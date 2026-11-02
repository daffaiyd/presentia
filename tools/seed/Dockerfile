# Panel admin Presentia. Bangun dari root repo:
#   docker build -f tools/seed/Dockerfile -t presentia-admin .
# Kunci service account TIDAK ikut di image; pasang saat container berjalan (lihat docker-compose.yml).
FROM node:22-alpine

WORKDIR /app
COPY tools/seed/package.json tools/seed/package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY tools/seed/common.js tools/seed/admin.js tools/seed/admin.html tools/seed/login.html ./
COPY assets/fonts/*.ttf ./fonts/

ENV NODE_ENV=production \
    HOST=0.0.0.0 \
    PORT=8787 \
    NO_OPEN=1 \
    FONTS_DIR=/app/fonts \
    SERVICE_ACCOUNT_FILE=/run/secrets/service-account.json

USER node
EXPOSE 8787
CMD ["node", "admin.js"]
