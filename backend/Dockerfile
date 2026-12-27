FROM node:24-bookworm-slim
WORKDIR /app
COPY package.json *.mjs ./
RUN mkdir /data && chown node:node /data
USER node
ENV PORT=8080 PUSH_DB_PATH=/data/push.sqlite
EXPOSE 8080
CMD ["node", "server.mjs"]
