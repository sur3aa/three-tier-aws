# Decisions, and what they cost

**A managed database instead of Postgres in a container.** The first attempt ran Postgres next to the app. That's fine until there are two app servers. RDS costs more each month, and in return it takes the backups, applies the patches and keeps a standby in another zone.

**AWS keeps the database password.** RDS makes it, stores it in Secrets Manager and changes it. It's never in the code, in the state file, or in the start script, which anyone with read access to EC2 can see. The app servers may read that one secret and no other. AWS changes it every seven days, so each server looks once a minute and restarts its app when the password is new. For up to a minute and a half, new connections can fail. An app that fetches the password itself would avoid that, but then the container would need AWS rights.

**One NAT gateway, not two.** If its zone fails, the servers in the other zone keep serving visitors but can't download a new container. So nothing new can start until it's back. A second one removes that risk and roughly doubles that part of the bill. For a shop that can't be down, I'd pay it.

**Plain HTTP inside the network.** The web tier talks to the app tier without encryption, inside a private network where only those two can talk. Rules for card payments or health data would ask for HTTPS there as well.

**No SSH at all.** You open a shell with Session Manager, IAM decides who may, and AWS keeps a record.

**The container can't use the server's AWS rights.** The metadata service answers only one network hop away, and the container is two. If somebody breaks into the app, they get the app.

**Fixed versions, never `latest`.** With `latest`, a server started on Tuesday and one started on Friday can run different code. The plan refuses it. The server image is the exception: it's the newest Amazon Linux at the time of the plan, so a plan can also show new servers because Amazon has released patches.

**A change replaces the servers a few at a time.** New ones must pass their health check before old ones go, and if they don't, AWS goes back to the previous version.

## Left out

- **Alerts.** [incident-drills](https://github.com/sur3aa/incident-drills) is about those.
- **A web firewall and a CDN.** Worth adding before real traffic.
- **Load balancer logs.** They need a bucket with its own policy and a limit on how long they're kept.
