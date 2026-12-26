FROM node:22-slim

WORKDIR /frontend

COPY package*.json ./

RUN npm ci

COPY . .

# Define API URL during build time
ARG API_URL=http://api:8080

ENV API_URL=${API_URL}

RUN npm run build

EXPOSE 3000

CMD ["npm", "start"]
#react is a js library it makes u devide interface into reusable component 
#while next.js :is a react framework with additional features like:
    #pages routing #backend api endpoints #