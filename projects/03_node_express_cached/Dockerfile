# 1. Base image
FROM node:22-alpine

# 2. Application working directory
WORKDIR /app

# 3. Copy dependency manifests FIRST
COPY package.json package-lock.json ./

# 4. Install production dependencies only
RUN npm ci --omit=dev && \
    npm cache clean --force

# 5. Copy application source AFTER dependencies
COPY --chown=node:node server.js ./

# 6. Configure production environment
ENV NODE_ENV=production

# 7. Document application port
EXPOSE 3000

# 8. Run as non-root user
USER node

# 9. Container health check
HEALTHCHECK --interval=30s \
            --timeout=5s \
            --start-period=10s \
            --retries=3 \
    CMD node -e "require('http').get('http://127.0.0.1:3000/health', r => process.exit(r.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"

# 10. Start application (exec form)
CMD ["node", "server.js"]
