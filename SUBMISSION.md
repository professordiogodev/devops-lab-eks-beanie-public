# Submission

Fork URL: <!-- paste the URL of your fork here -->

## Files to commit

- [ ] `cluster.yaml`: your eksctl cluster definition
- [ ] `k8s/kustomization.yaml` and `k8s/ingress.yaml`
- [ ] `notes.md` with your commands and what you saw (optional)

## Questions

Answer in your own words. Where a question asks for output, paste it in a code block.

### Q1. Paste your `cluster.yaml`. Which two decisions in it cost money, and why did you disable the NAT gateway (and what do you give up by putting the nodes in public subnets)?

**Your answer:**

<!-- replace this line with your answer -->

### Q2. What did `eksctl create cluster` build for you? List the CloudFormation stacks it created and the AWS resources inside the first one. Who runs the control plane, and who patches the nodes?

**Your answer:**

<!-- replace this line with your answer -->

### Q3. Paste `docker push` output or `aws ecr describe-images`. How do the nodes get permission to pull from ECR, and what would break if the repository were in another account?

**Your answer:**

<!-- replace this line with your answer -->

### Q4. Paste `kubectl kustomize k8s/`. Why use `images:` in kustomize instead of editing the image name in five files?

**Your answer:**

<!-- replace this line with your answer -->

### Q5. Paste `kubectl describe sa aws-load-balancer-controller -n kube-system` and the statement of the controller IAM policy that allows deleting a load balancer. How does the pod get its AWS permissions without any key, and what does the tag condition on that statement stop the controller from doing?

**Your answer:**

<!-- replace this line with your answer -->

### Q6. Paste `kubectl get ingress -n beanie` and `curl -i http://<load balancer>/api/menu`. Count the hops from the internet to a gateway pod, and say which of them is a real AWS load balancer and what you gave up by choosing `target-type: ip`.

**Your answer:**

<!-- replace this line with your answer -->

### Q7. Why is the `gateway` Service of type ClusterIP when the Ingress still ends up with a public load balancer? What does it cost to give every service its own load balancer?

**Your answer:**

<!-- replace this line with your answer -->

### Q8. Teardown order matters: what happens if you uninstall the controller before you delete the Ingress, or delete the cluster before either? Paste the output of `./verify-teardown.sh`.

**Your answer:**

<!-- replace this line with your answer -->

### Q9. Paste the output of `./verify.sh`. It must end with **ALL CHECKS PASSED**.

**Your answer:**

<!-- replace this line with your answer -->

### Q10. **Tear down.** Paste the output of `./verify-teardown.sh`. It must end with **TEARDOWN VERIFIED**.

**Your answer:**

<!-- replace this line with your answer -->
