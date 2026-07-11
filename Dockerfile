FROM node:20-alpine

RUN npm install -g @anthropic-ai/claude-code @openai/codex

COPY scripts/ping.sh /scripts/ping.sh
RUN chmod +x /scripts/ping.sh

WORKDIR /workspace

CMD ["/scripts/ping.sh"]
