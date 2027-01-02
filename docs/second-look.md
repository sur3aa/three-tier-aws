# What my second attempt still got wrong

The design tests were green from the first day. They check a plan, and these only go wrong when it's built, or a week later. I found them by reading the code again and asking what happens in the first minute, and then on day eight. Nothing here has been applied to a real account, so there may be more.

| What was wrong | What would have happened |
| --- | --- |
| The database password was read once, when a server started | AWS changes it every seven days. After a week the app couldn't make new connections |
| Nothing made the servers wait for the way out, the firewall rule or their permissions | The first servers could fail to download the app, and be replaced again and again until the rest was there |
| The public load balancer could be made before the internet gateway | AWS refuses, and the first run stops with an error |
| The servers had the ready-made policy for Session Manager | It can also read every parameter in the account. They were meant to read one secret |
| A subnet's addresses came from its place in the list of zones | Adding a zone at the front would have tried to rebuild the database's network |
| The same zone twice, a zone or certificate from another region, an Arm server type, a name like `my--shop` | A confusing error, or a stop halfway through, with half of it built and costing money |
| The README said to run `tofu destroy` afterwards | The database is protected against that by default, so it would have stayed, with its bill |

The order is now read from `tofu graph`, and the start script is run for real in an Amazon Linux container, where the password is changed, AWS stops answering and a start fails.
