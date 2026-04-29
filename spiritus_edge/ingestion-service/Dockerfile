# api/Dockerfile
FROM node:18-alpine
WORKDIR /app
COPY api/package*.json ./
RUN npm ci
COPY api/ ./
CMD ["npm", "start"]