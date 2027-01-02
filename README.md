# Three tiers on AWS, second attempt

[![tests](https://github.com/sur3aa/three-tier-aws/actions/workflows/tests.yml/badge.svg)](https://github.com/sur3aa/three-tier-aws/actions/workflows/tests.yml)

In October 2025 I deployed a web app on AWS for a cloud subject at RMIT: two load balancers, two groups of servers, Terraform, and a GitHub Actions pipeline. It worked well enough to hand in. Reading it again, I found six things I wouldn't want in a real company.

This is the version I'd build now, with a test for the mistakes that a test can catch. Later I read my own second attempt the same way, and found [more that would have gone wrong](docs/second-look.md).

| First attempt | Why it's a problem | Now |
| --- | --- | --- |
| The app tier's load balancer was open to the internet | Anyone could skip the website and talk to the app directly | It's internal, and accepts only the web servers |
| Servers were checked by machine, not by app | If the app crashed, the server still looked healthy and was never replaced | The load balancer decides, by asking the app |
| The start scripts were sent without their values filled in | The servers received the text `${db_host}` instead of an address | They're filled in, and a test reads the result |
| Two app servers, and no database they could share | It had worked with one server, where the database was next door | One managed database in two zones |
| The pipeline changed AWS on every push, with no one looking | A typo on `main` goes straight to the live site | See [releasing changes](docs/releasing.md) |
| Everything ran in the default network, on plain HTTP | Servers had public addresses, and traffic could be read on the way | Private servers, HTTPS at the front door |

## What it looks like

```mermaid
flowchart TB
    U[Visitor] -- HTTPS --> LB1[Public load balancer]
    subgraph Private network, two zones
        LB1 --> W[Web servers, 2 to 4]
        W --> LB2[Internal load balancer]
        LB2 --> A[App servers, 2 to 4]
        A --> D[(Postgres, with a standby)]
    end
    S[Secrets Manager] -. password .-> A
```

Each arrow is the only way in. The web servers can't reach the database, and the database can't reach anything.

## Trying it

The tests need [OpenTofu](https://opentofu.org/) 1.10 or later and no AWS account:

```console
$ tofu init -backend=false
$ tofu test                 # the design, on a pretend AWS
$ python3 tests/order.py    # is everything there before a server needs it?
$ bash tests/start.sh       # the real start script, in an Amazon Linux container
$ bash tests/break-it.sh    # makes 24 mistakes on purpose
```

The last one makes one mistake at a time and checks that the tests notice it. `start.sh` needs Docker on Linux.

To build it for real you need an AWS account, a certificate, a bucket for the state and two public containers that answer `/health` on port 8080. The servers can't sign in to a private registry.

```console
$ tofu init -backend-config="bucket=YOUR-BUCKET" -backend-config="region=ap-southeast-2"
$ tofu plan -var certificate_arn=... -var web_image=... -var app_image=...
```

**AWS charges for this by the hour**, mostly for the database, the NAT gateway and the two load balancers. Read the plan first. For a practice copy, add `-var keep_database_safe=false`. Without it the database refuses to be deleted, which is right for a real shop, but `tofu destroy` then stops halfway and the bill carries on.

## Where it stands

The first version ran on AWS, in the university's lab account. **This one hasn't been applied to a real account.** The tests use a pretend AWS, and the start script runs with stand-ins for AWS and Docker. So they check the design, and not whether AWS accepts every setting.

[Decisions and what they cost](docs/decisions.md) · [Releasing changes safely](docs/releasing.md)

MIT licence. The app from the assignment belongs to RMIT and isn't here.
