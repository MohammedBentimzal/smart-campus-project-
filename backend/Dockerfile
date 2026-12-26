FROM node:22-slim

WORKDIR /app

ENV NODE_ENV=production \
    PORT=8080

# Copy dependency files to benefit from Docker caching
COPY package*.json ./

# Install production dependencies only
RUN npm ci --omit=dev

# Copy application source code
COPY --chown=node:node src/ ./src/

# Execute the application as a non-root user
USER node

EXPOSE 8080

# Check application health
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "require('http').get('http://127.0.0.1:8080/api/health',r=>process.exit(r.statusCode===200?0:1)).on('error',()=>process.exit(1))"

# Start the application
CMD ["node", "src/server.js"]