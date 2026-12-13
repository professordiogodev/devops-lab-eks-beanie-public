<p align="center"><img src="assets/banner.svg" alt="EKS: A Public URL for Beanie" width="100%"></p>

| | |
|-|-|
| **Time** | 140-170 min |
| **Cost** | about 1 to 2 US dollars if you finish and tear down the same day (control plane $0.10/hour, two nodes, one load balancer) |
| **You need** | An AWS administrator user, the AWS CLI v2, eksctl, kubectl, helm, Docker, git, curl and a terminal |

> [!TIP]
> **Read this the day before:** [`before.pdf`](before.pdf) is one page with the problem, the steps, the key ideas and the traps of this lab. It takes five minutes.

## How this lab works

1. **Fork** this repository to your own GitHub account (button at the top right).
2. Clone **your fork** in your Ubuntu environment (WSL on Windows, your OrbStack machine on Mac).
3. Read the lab below (the same text is in [`LAB.md`](LAB.md)) and follow the mission. A word in angle brackets in a command, like `<handle>` or `<id>`, is a placeholder: replace it, brackets included, with your own value.
4. Answer the questions in [`SUBMISSION.md`](SUBMISSION.md). Where a question asks for output, paste it in a code block. No screenshots needed.
5. Commit and push. Open the **Actions** tab of your fork (click *I understand my workflows, go ahead and enable them* the first time). The **Lab check** shows what is still missing.
6. When the check is green, **submit the URL of your fork** in the course platform.

> [!NOTE]
> The check only looks at your answers and any files the lab asks you to commit. Your instructor reads your work and may ask you to explain any line.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## 🎬 The situation

<p align="center"><img src="assets/gifs/situation.gif?v=24423515" width="300" alt="A load balancer owned by Kubernetes that must be removed before the cluster"></p>

```text
PRICE LIST - Beanie on Amazon EKS
EKS control plane      about $0.10 per hour, whether or not anything runs on it
Worker nodes           by the hour
Load balancer          by the hour
Everything above       REAL and BILLABLE, from the first minute
```

Beanie runs beautifully on your laptop. The cafe owner wants to show it to the first customers on Monday, and "on my laptop" is not an address. You will put it on **Amazon EKS**, AWS's managed Kubernetes, behind a real load balancer.

Read the price list twice, because the second thing that makes this lab different is that **deleting it is harder than creating it**. A Kubernetes Service or Ingress creates an AWS load balancer that Kubernetes owns. Delete the cluster before the controller that created it and the load balancer survives, keeps billing and blocks the deletion of the VPC. The order of teardown is part of the lesson, and part of the grade.

> [!IMPORTANT]
> **Your mission**
> - Define the cluster in a file (`cluster.yaml`) and create it with `eksctl`, without a NAT gateway
> - Create an ECR repository, build the image for the right CPU architecture and push it
> - Deploy Beanie with `kustomize`, changing the image in one place
> - Install the **AWS Load Balancer Controller** with Helm, give it AWS permissions through IRSA (no keys), and publish **only the public API** through an Ingress that becomes an Application Load Balancer
> - Place an order from the internet, then tear everything down in the right order and prove it

**Time:** 140-170 min (cluster creation is 15 min and deletion 10-15, and you do other parts while they run) | **Cost:** about 1 to 2 US dollars if you finish and tear down the same day | **You need:** an AWS administrator user, the AWS CLI v2, `eksctl`, `kubectl`, `helm`, Docker, git, curl and a terminal. Everything uses `us-east-1`.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 0 - Prepare

Fork this repository, clone your fork and run:

```bash
./setup.sh
```

Run it **without** `sudo`.

It checks your tools and AWS login, clones Beanie into `beanie/` and prints the names to use (cluster `beanie-eks-<handle>`, ECR repository `beanie-eks-<handle>`). Everyone on the course shares one AWS account, so every name and tag carries **your handle** (your IAM user name, shortened; `setup.sh` prints it). Wherever this page says `<handle>`, use that word, and never touch a resource that carries someone else's. **It creates nothing in AWS.** Read `Dockerfile` (it is the same image as in the Kubernetes labs) and the manifests in `k8s/base/`: they are complete and have no ingress; the image is just called `beanie`.

> [!NOTE]
> **Think** The cost clock starts in Part 1. Write down the time now. At the end of the lab, compare it with the time you finish teardown.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 1 - The cluster, as a file

<p align="center"><img src="assets/gifs/recon.gif?v=431a9407" width="640" alt="Terminal: the eksctl dry run shows one node group of two t3.medium nodes in us-east-1 and the NAT gateway disabled, before any money is spent"></p>

Write `cluster.yaml` (the comments in the file say what it must contain), then check it before you spend money:

```bash
eksctl create cluster -f cluster.yaml --dry-run
```

Two lines decide most of the bill: the **node group** and the **NAT gateway**. By default `eksctl` builds a VPC with private subnets and a NAT gateway so that nodes have no public address. A NAT gateway costs about 4.5 cents an hour plus data, as much as a node. For this lab you disable it and let the nodes live in public subnets (they still sit behind security groups). In production you would keep the NAT and the private subnets.

<details>
<summary>Show the shape of <code>cluster.yaml</code></summary>

```yaml
apiVersion: eksctl.io/v1alpha5
kind: ClusterConfig

metadata:
  name: beanie-eks-<handle>
  region: us-east-1
  tags:
    lab: eks-beanie-public
    student: <handle>

vpc:
  nat:
    gateway: Disable          # no NAT gateway: nodes use public subnets in this lab

managedNodeGroups:
  - name: workers
    instanceType: t3.medium
    desiredCapacity: 2
    minSize: 2
    maxSize: 3
    volumeSize: 20
    tags:
      lab: eks-beanie-public
      student: <handle>
```

</details>

When the dry run looks right:

```bash
eksctl create cluster -f cluster.yaml
```

> [!TIP]
> **Do not stare at it.** The command takes about 15 minutes and keeps your terminal busy. Open a **second terminal** and do **Part 2 (the image in ECR)** while the cluster builds: it needs no cluster. Part 3's `kubectl` commands need the cluster, so they wait.

While it runs, open the CloudFormation console: `eksctl` creates **two stacks**, one for the cluster and its network and one for the node group. Read the resources in them.

```bash
kubectl get nodes -o wide
kubectl get pods -A
```

> [!NOTE]
> **Think** Who runs the Kubernetes control plane (API server, etcd, scheduler)? Where in your account does it appear? Who patches the operating system on the nodes?

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 2 - The image, in ECR

The nodes cannot pull an image from your laptop. Create a private repository with scanning on push, tag it `lab=eks-beanie-public` and `student=<handle>`, and push the image.

```bash
aws ecr create-repository --region us-east-1 --repository-name beanie-eks-<handle> --image-scanning-configuration scanOnPush=true \
  --tags Key=lab,Value=eks-beanie-public Key=student,Value=<handle>
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com
docker build --platform linux/amd64 -t beanie:0.1.0 .
docker tag beanie:0.1.0 <account>.dkr.ecr.us-east-1.amazonaws.com/beanie-eks-<handle>:0.1.0
docker push <account>.dkr.ecr.us-east-1.amazonaws.com/beanie-eks-<handle>:0.1.0
```

The `--platform linux/amd64` matters: on an Apple-silicon Mac Docker builds an arm64 image by default, the x86 nodes pull it happily and the container dies with `exec format error`.

> [!NOTE]
> **Predict** The nodes pull from ECR without any password in your manifests. Where does their permission come from? (Look at the IAM role `eksctl` attached to the node group.)

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 3 - Deploy with kustomize

Write `k8s/kustomization.yaml` (see its comments).

<details>
<summary>Show the shape of the kustomization</summary>

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - base/               # the folder, which has its own kustomization.yaml
  - ingress.yaml
images:
  - name: beanie        # the image name the base manifests use
    newName: <account id>.dkr.ecr.us-east-1.amazonaws.com/beanie-eks-<handle>
    newTag: "0.1.0"
```

</details>

Before you apply anything, **look at what you are about to apply**:

```bash
kubectl kustomize k8s/ | grep image:
```

Every image line must show your ECR address. Then apply and wait:

```bash
kubectl apply -k k8s/
kubectl get pods -n beanie -w
```

`ingress.yaml` applies without an error, but look at it: `kubectl get ingress -n beanie`. The ADDRESS column stays empty, because the Ingress is only a note and nothing reads it yet. Part 4 installs the program that does.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 4 - One front door

You do not want five load balancers (one per service) and you do not want the pods on the internet. You want **one** load balancer and a rule that says which paths go where. In Kubernetes that rule is an **Ingress**, and a program called an **ingress controller** reads it and builds the load balancer.

On EKS the standard choice is the **AWS Load Balancer Controller**: it watches Ingress objects and asks AWS to build an **Application Load Balancer** (ALB) for them. (The community `ingress-nginx` controller you will see in older tutorials was retired in March 2026: no more fixes. Know it, do not start with it.)

The controller is just a pod, but it has to **create load balancers in your AWS account**. Which permission does it use, and where does the pod get it from? Not from keys in a file. You will connect the cluster to IAM so that one Kubernetes service account is allowed to assume one IAM role. This is called **IRSA** (IAM Roles for Service Accounts).

1. **Let IAM trust the cluster.** Create the cluster's OIDC identity provider:

```bash
eksctl utils associate-iam-oidc-provider --cluster beanie-eks-<handle> --region us-east-1 --approve
```

2. **The permissions.** The controller's authors publish the IAM policy it needs, pinned to the version you will install. Download it and **read it** before you create anything:

```bash
curl -o iam_policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v3.6.3/docs/install/iam_policy.json
aws iam create-policy --policy-name AWSLoadBalancerControllerIAMPolicy-<handle> \
  --policy-document file://iam_policy.json \
  --tags Key=lab,Value=eks-beanie-public Key=student,Value=<handle>
```

3. **The role and the service account.** One command creates the IAM role (trusted only by that service account of your cluster), attaches your policy to it, and creates the Kubernetes service account with the role's ARN written on it:

```bash
eksctl create iamserviceaccount --cluster beanie-eks-<handle> --region us-east-1 \
  --namespace kube-system --name aws-load-balancer-controller \
  --role-name beanie-lbc-<handle> \
  --attach-policy-arn arn:aws:iam::<account id>:policy/AWSLoadBalancerControllerIAMPolicy-<handle> \
  --approve
kubectl describe sa aws-load-balancer-controller -n kube-system | grep -i role
```

4. **Install the controller** with Helm, pinned to the version of the policy you read, and tell it which cluster and VPC it works for (`aws eks describe-cluster --region us-east-1 --name beanie-eks-<handle> --query cluster.resourcesVpcConfig.vpcId --output text`):

```bash
helm repo add eks https://aws.github.io/eks-charts
helm repo update
helm install aws-load-balancer-controller eks/aws-load-balancer-controller -n kube-system --version 3.6.3 \
  --set clusterName=beanie-eks-<handle> --set region=us-east-1 --set vpcId=<vpc id> \
  --set serviceAccount.create=false --set serviceAccount.name=aws-load-balancer-controller
kubectl get deployment -n kube-system aws-load-balancer-controller
```

> [!NOTE]
> **Think** Look inside `iam_policy.json` for the statements that allow `elasticloadbalancing:DeleteLoadBalancer` and `ec2:DeleteSecurityGroup`. They carry a **condition on a tag**. What does that condition stop this controller from doing to load balancers it did not create?

Now write `k8s/ingress.yaml`.

<details>
<summary>Show the skeleton of an Ingress and the names of the annotations</summary>

An Ingress is an ordinary Kubernetes object. The AWS controller reads its settings from annotations whose names start with `alb.ingress.kubernetes.io/`:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: beanie
  namespace: beanie
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing        # reachable from the internet
    alb.ingress.kubernetes.io/target-type: ip                # straight to the pod IPs
    # alb.ingress.kubernetes.io/healthcheck-path: ...        # yours
    # alb.ingress.kubernetes.io/tags: key=value,key=value    # yours (lab and student)
spec:
  ingressClassName: alb
  rules:
    - http:
        paths:
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: gateway
                port:
                  number: 8000
```

</details>

Everything the controller needs to know is in **annotations** on the Ingress (read the controller's annotation list in its documentation; the TODO in the file names what to decide):

- `ingressClassName: alb`, **path `/api` only** (type `Prefix`), to the Service `gateway` on port 8000. Do not route `/`: the gateway also serves `/metrics`, `/docs` and `/chaos`, and none of them belongs on the internet.
- The load balancer must be **internet-facing**, send traffic **straight to the pod IPs** (`target-type: ip`), and check health on the gateway's `/healthz` (the default path `/` is not healthy on this service).
- The load balancer must be **tagged** `lab = eks-beanie-public` and `student = <handle>`, like everything else you create.

```bash
kubectl apply -k k8s/
kubectl get ingress -n beanie -w
```

After two or three minutes the ADDRESS column shows a long AWS DNS name: an **Application Load Balancer** that the controller asked AWS to create. Find it in the EC2 console (Load Balancers), then its listener, its rule for `/api` and its target group. Then:

```bash
curl -i http://<load balancer name>/api/menu
curl -i http://<load balancer name>/metrics
```

Menu: 200. Metrics: 404 from the load balancer itself. DNS and the health checks need two or three minutes; be patient before you debug.

> [!NOTE]
> **Think** Count every hop between your terminal and a gateway pod: DNS, the ALB, the pod IP. There is no node and no proxy pod in the middle. Which of the hops did AWS create, which did Kubernetes configure, which did you write? What did you give up by choosing `target-type: ip`, and what did you win?

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 5 - Prove it

<p align="center"><img src="assets/gifs/verify.gif?v=249626fe" width="640" alt="Terminal: the checker passes 19 of 19: one internet-facing Application Load Balancer built by the controller, /api answers 200, an order is paid through the internet, and /metrics and /docs return 404"></p>

Place an order from the internet:

```bash
curl -s -X POST http://<load balancer name>/api/orders -H 'Content-Type: application/json' \
  -d '{"customer": "Ana", "items": [{"item_id": "flat-white", "quantity": 2}]}'
```

Then run the checker:

```bash
./verify.sh
```

It reads the cluster, node group, VPC, ECR repository, Deployments, Ingress and load balancer from AWS and Kubernetes (it builds its own kubeconfig), and uses the public URL. Fix what is red and run it again until it ends with **ALL CHECKS PASSED**. **Paste the output into `SUBMISSION.md` before you tear down**: after teardown nothing can be verified.

> [!TIP]
> **Stuck?** `exec format error` in a pod: arm64 image (rebuild with `--platform linux/amd64`). `ImagePullBackOff` with `no basic auth credentials`: wrong account or region in the image name. Nodes `NotReady` for minutes: wait, or check the node group stack events. The Ingress has no ADDRESS after five minutes: read the controller's log (`kubectl logs -n kube-system deployment/aws-load-balancer-controller`); `AccessDenied` means the role or the service account annotation is wrong, `couldn't auto-discover subnets` means the public subnets lack the `kubernetes.io/role/elb` tag. The load balancer name does not resolve: wait; an ALB takes 2 to 3 minutes. `curl` answers 503 or hangs: the target group has no healthy targets yet (EC2 console > Target Groups), usually a wrong health check path.

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Part 6 - Take it all down, in order

```bash
./teardown.sh
./verify-teardown.sh
```

> [!TIP]
> Start `./teardown.sh` and **use the 10 to 15 minutes** it takes to fill in your answers in `SUBMISSION.md`. Do not close the terminal before `./verify-teardown.sh` says `TEARDOWN VERIFIED`.

`teardown.sh` does it in the order that works: delete the Ingress **while the controller still runs** (the controller deletes the load balancer), then remove the controller, delete the namespaces (volumes), wait until no load balancer of the cluster is left, run `eksctl delete cluster` (node group, cluster, VPC, the IRSA role and OIDC provider, stacks), then delete your IAM policy and the ECR repository. It takes 10 to 15 minutes.

> [!NOTE]
> **Think** What would have happened if you had run `eksctl delete cluster` first? (Try to answer, then look up what stops CloudFormation from deleting a VPC that still contains a load balancer's network interfaces.)

<p align="center"><img src="assets/divider.svg" alt="" width="100%"></p>

## Level up (optional)

- Put `iam.withOIDC: true` in `cluster.yaml` so the cluster is born with its OIDC provider. Which step of Part 4 disappears?
- Install `ingress-nginx` next to the AWS controller with its own Ingress class and compare the two load balancers it creates (a Network Load Balancer in front of NGINX pods). Why is it harder to justify in 2026?
- Add `alb.ingress.kubernetes.io/group.name` to two Ingresses. What do you gain (one ALB for many Ingresses) and what do you pay for?
- Attach AWS WAF to the ALB. Which request would you block first?
- Add TLS: request an ACM certificate (or use cert-manager) and serve HTTPS.
- Install the EBS CSI driver add-on and run the PostgreSQL StatefulSet from the previous lab on gp3 volumes. Why do volumes appear in `verify-teardown.sh`?

<!-- teardown:start (generated by labs.py, do not edit) -->
## Tear down (mandatory)

<p align="center"><img src="assets/gifs/teardown.gif?v=b0f57c71" width="640" alt="Terminal: teardown removes the ingress and its load balancer, the controller, the cluster, the IAM policy and the ECR repository, then verify-teardown prints TEARDOWN VERIFIED 7 of 7"></p>

Resources left behind cost money, keep doors open and pollute the next lab. Removing what you created is part of the job, so it is part of the submission: **you must prove it is gone**.

Do this **last**, after you have pasted your `verify` output into `SUBMISSION.md` (once you tear down, the lab can no longer be verified).

1. Run `./teardown.sh`. It deletes the Ingress while the controller still runs (so the load balancer goes), removes the controller, runs `eksctl delete cluster`, then deletes your IAM policy and the ECR repository. It takes 10 to 15 minutes. Do not close the terminal before it finishes.

Then run the proof:

```bash
./verify-teardown.sh
```

It prints a list of checks and must end with **TEARDOWN VERIFIED**. If it reports leftovers, remove them and run it again. Paste the full output in your submission.
<!-- teardown:end -->

<!-- submission:start (generated by labs.py, do not edit) -->
## 📬 Submission

Answer the questions in `SUBMISSION.md` in **your fork** (paste output in code blocks where asked), push, then submit the **URL of your fork**.

**Files to commit**

- `cluster.yaml`: your eksctl cluster definition
- `k8s/kustomization.yaml` and `k8s/ingress.yaml`
- `notes.md` with your commands and what you saw (optional)

**Questions to answer**

1. Paste your `cluster.yaml`. Which two decisions in it cost money, and why did you disable the NAT gateway (and what do you give up by putting the nodes in public subnets)?
2. What did `eksctl create cluster` build for you? List the CloudFormation stacks it created and the AWS resources inside the first one. Who runs the control plane, and who patches the nodes?
3. Paste `docker push` output or `aws ecr describe-images`. How do the nodes get permission to pull from ECR, and what would break if the repository were in another account?
4. Paste `kubectl kustomize k8s/`. Why use `images:` in kustomize instead of editing the image name in five files?
5. Paste `kubectl describe sa aws-load-balancer-controller -n kube-system` and the statement of the controller IAM policy that allows deleting a load balancer. How does the pod get its AWS permissions without any key, and what does the tag condition on that statement stop the controller from doing?
6. Paste `kubectl get ingress -n beanie` and `curl -i http://<load balancer>/api/menu`. Count the hops from the internet to a gateway pod, and say which of them is a real AWS load balancer and what you gave up by choosing `target-type: ip`.
7. Why is the `gateway` Service of type ClusterIP when the Ingress still ends up with a public load balancer? What does it cost to give every service its own load balancer?
8. Teardown order matters: what happens if you uninstall the controller before you delete the Ingress, or delete the cluster before either? Paste the output of `./verify-teardown.sh`.
9. Paste the output of `./verify.sh`. It must end with **ALL CHECKS PASSED**.
10. **Tear down.** Paste the output of `./verify-teardown.sh`. It must end with **TEARDOWN VERIFIED**.
<!-- submission:end -->
