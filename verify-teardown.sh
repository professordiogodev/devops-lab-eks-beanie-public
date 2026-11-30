#!/usr/bin/env bash
# Proves the lab left nothing in AWS. Run with: ./verify-teardown.sh
set -u
cd "$(dirname "$0")"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) || { echo "No working AWS credentials." >&2; exit 1; }
H=$(bash .lab/handle.sh) || exit 1
R=us-east-1; C=beanie-eks-$H
echo "Checking account $ACCOUNT, region $R, handle $H"
pass=0; failn=0
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; failn=$((failn+1)); fi; }
empty() { local r; r=$(eval "$1" 2>/dev/null); [ -z "$r" ] || [ "$r" = None ]; }
check "no EKS cluster $C" bash -c "! aws eks describe-cluster --name $C --region $R"
check "no CloudFormation stack of $C" empty "aws cloudformation list-stacks --region $R --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE CREATE_IN_PROGRESS DELETE_IN_PROGRESS DELETE_FAILED ROLLBACK_COMPLETE --query \"StackSummaries[?starts_with(StackName, 'eksctl-$C-cluster') || starts_with(StackName, 'eksctl-$C-nodegroup-') || starts_with(StackName, 'eksctl-$C-addon-iamserviceaccount-')].StackName\" --output text"
check "no VPC of the cluster" empty "aws ec2 describe-vpcs --region $R --filters Name=tag:alpha.eksctl.io/cluster-name,Values=$C --query 'Vpcs[].VpcId' --output text"
check "no EC2 instance of the cluster" empty "aws ec2 describe-instances --region $R --filters Name=tag:lab,Values=eks-beanie-public Name=tag:student,Values=$H Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text"
check "no load balancer created for the cluster" bash -c "for a in \$(aws elbv2 describe-load-balancers --region $R --query 'LoadBalancers[].LoadBalancerArn' --output text); do aws elbv2 describe-tags --resource-arns \$a --region $R --query \"TagDescriptions[].Tags[?Key=='kubernetes.io/cluster/$C' || (Key=='elbv2.k8s.aws/cluster' && Value=='$C')]\" --output text | grep -q . && exit 1; done; exit 0"
check "no unattached EBS volume of the cluster" empty "aws ec2 describe-volumes --region $R --filters Name=tag-key,Values=kubernetes.io/cluster/$C --query 'Volumes[].VolumeId' --output text"
check "no security group left by the load balancer controller" empty "aws ec2 describe-security-groups --region $R --filters Name=tag:elbv2.k8s.aws/cluster,Values=$C --query 'SecurityGroups[].GroupId' --output text"
check "no IAM policy AWSLoadBalancerControllerIAMPolicy-$H" bash -c "! aws iam get-policy --policy-arn arn:aws:iam::$ACCOUNT:policy/AWSLoadBalancerControllerIAMPolicy-$H"
check "no IAM role beanie-lbc-$H" bash -c "! aws iam get-role --role-name beanie-lbc-$H"
check "no OIDC provider of the cluster" bash -c "for p in \$(aws iam list-open-id-connect-providers --query 'OpenIDConnectProviderList[].Arn' --output text); do aws iam list-open-id-connect-provider-tags --open-id-connect-provider-arn \$p --query \"Tags[?Key=='alpha.eksctl.io/cluster-name' && Value=='$C']\" --output text | grep -q . && exit 1; done; exit 0"
check "no ECR repository $C" bash -c "! aws ecr describe-repositories --repository-names $C --region $R"
echo
if [ "$failn" -eq 0 ]; then echo "TEARDOWN VERIFIED ($pass/$pass) in account $ACCOUNT"; else echo "NOT CLEAN: $failn leftover(s). Remove them and run this again."; fi
exit "$failn"
