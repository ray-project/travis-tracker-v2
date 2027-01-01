resource "aws_iam_user" "logs_uploader" {
  name = "travis-logs-uploader"
}

resource "aws_iam_user_policy" "uploader_writeonly_logs" {
  name = "write-only-to-bucket"

  user   = aws_iam_user.logs_uploader.name
  policy = <<POLICY
{
  "Statement": [
    {
      "Action": "s3:PutObject",
      "Effect": "Allow",
      "Resource": "${aws_s3_bucket.logs.arn}/*",
      "Sid": "write"
    }
  ],
  "Version": "2012-10-17"
}
POLICY
}

resource "aws_iam_user" "site_uploader" {
  name = "travis-site-uploader"
}

resource "aws_iam_user_policy" "uploader_readonly_logs" {
  name = "readonly-logs-bucket"

  user   = aws_iam_user.site_uploader.name
  policy = <<POLICY
{
  "Statement": [
    {
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Effect": "Allow",
      "Resource": [
        "${aws_s3_bucket.logs.arn}",
        "${aws_s3_bucket.logs.arn}/*"
      ],
      "Sid": "read"
    }
  ],
  "Version": "2012-10-17"
}
POLICY
}

resource "aws_iam_user_policy" "uploader_readwrite_site" {
  name = "readwrite-site-bucket"

  user   = aws_iam_user.site_uploader.name
  policy = <<POLICY
{
  "Statement": [
    {
      "Action": [
        "s3:PutObject",
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Effect": "Allow",
      "Resource": [
        "${aws_s3_bucket.site.arn}",
        "${aws_s3_bucket.site.arn}/*"
      ],
      "Sid": "readwrite"
    }
  ],
  "Version": "2012-10-17"
}
POLICY
}

# GitHub Actions in this repository signs in to AWS with OIDC: a workflow run
# presents a token signed by GitHub and gets short-lived credentials for the
# role below. No access key is stored in the repository.
resource "aws_iam_openid_connect_provider" "github_actions" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]

  # AWS no longer checks these for GitHub, but this provider version requires
  # the argument.
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]
}

# Replaces the access key of the `travis-site-uploader` user. Only runs of
# this repository's workflows on the master branch can assume it.
resource "aws_iam_role" "site_uploader" {
  name = "travis-site-uploader-github-actions"

  assume_role_policy = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "GitHubActionsOnMaster",
      "Effect": "Allow",
      "Principal": {
        "Federated": "${aws_iam_openid_connect_provider.github_actions.arn}"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
          "token.actions.githubusercontent.com:sub": "repo:ray-project/travis-tracker-v2:ref:refs/heads/master"
        }
      }
    }
  ]
}
POLICY
}

resource "aws_iam_role_policy" "site_uploader_readonly_logs" {
  name = "readonly-logs-bucket"

  role   = aws_iam_role.site_uploader.name
  policy = aws_iam_user_policy.uploader_readonly_logs.policy
}

resource "aws_iam_role_policy" "site_uploader_readwrite_site" {
  name = "readwrite-site-bucket"

  role   = aws_iam_role.site_uploader.name
  policy = aws_iam_user_policy.uploader_readwrite_site.policy
}

# The next two match policies that were added to the `travis-site-uploader`
# user by hand: the dashboard reads test states from the CI account.
resource "aws_iam_role_policy" "site_uploader_read_ci_results" {
  name = "AllowReadCIResults"

  role   = aws_iam_role.site_uploader.name
  policy = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::ray-ci-results/*"
    }
  ]
}
POLICY
}

resource "aws_iam_role_policy" "site_uploader_assume_go_flaky_dashboard" {
  name = "AllowAssumeRoleGoFlakyDashboard"

  role   = aws_iam_role.site_uploader.name
  policy = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "sts:AssumeRole",
      "Resource": "arn:aws:iam::029272617770:role/go-flaky-dashboard"
    }
  ]
}
POLICY
}
