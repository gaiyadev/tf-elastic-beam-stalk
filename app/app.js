const express = require("express");

const app = express();
// Elastic Beanstalk's nginx proxy forwards to this port
const port = process.env.PORT || 8080;

app.get("/", (req, res) => {
  res.json({ message: "Hello from Express on Elastic Beanstalk" });
});

app.get("/health", (req, res) => res.send("OK"));

app.listen(port, () => console.log(`Listening on ${port}`));
