"""
PySpark Preprocessing Pipeline
Dataset: AtlasUnified/atlas-math-sets
"""

from pyspark.sql import SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import IntegerType
import matplotlib
matplotlib.use('Agg')  # Non-interactive backend for EMR
import matplotlib.pyplot as plt
import os
import boto3

# ---------------------------
# Initial Configurations
# ---------------------------

BUCKET        = "25xbvh-bucket-project"
RAW_PREFIX    = "dataset/raw"
OUTPUT_PREFIX = "dataset/processed"
EDA_PREFIX    = "dataset/eda"
REGION        = "ca-central-1"

# Input file paths on S3
TRAIN_PATH = f"s3://{BUCKET}/{RAW_PREFIX}/atlas-math-train.jsonl"
VAL_PATH   = f"s3://{BUCKET}/{RAW_PREFIX}/atlas-math-val.jsonl"
TEST_PATH  = f"s3://{BUCKET}/{RAW_PREFIX}/atlas-math-test.jsonl"

# Output paths on S3
TRAIN_OUT  = f"s3://{BUCKET}/{OUTPUT_PREFIX}/train/"
VAL_OUT    = f"s3://{BUCKET}/{OUTPUT_PREFIX}/val/"
TEST_OUT   = f"s3://{BUCKET}/{OUTPUT_PREFIX}/test/"

# Local temp directory on EMR master node for EDA figures
LOCAL_EDA  = "/tmp/eda_figures"
os.makedirs(LOCAL_EDA, exist_ok=True)


# -----------------------------
# Spark Sessions Initialization
# -----------------------------

spark = SparkSession.builder \
    .appName("25xbvh-math-preprocessing") \
    .config("spark.sql.shuffle.partitions", "200") \
    .config("spark.executor.memory", "4g") \
    .config("spark.driver.memory", "4g") \
    .getOrCreate()

# Set log level to reduce noise
spark.sparkContext.setLogLevel("WARN")

print("=" * 60)
print("Spark Session initialized successfully")
print(f"Spark version: {spark.version}")
print("=" * 60)


# ---------------------------
# Load Data From S3 Bucket
# ---------------------------

print("\n[Step 2] Loading raw JSONL files from S3...")

# Load each split separately dataset is pre-split by HuggingFace
# This preserves the original train/val/test structure to avoid data leakage
df_train = spark.read.json(TRAIN_PATH)
df_val   = spark.read.json(VAL_PATH)
df_test  = spark.read.json(TEST_PATH)

print(f"  Train samples : {df_train.count():,}")
print(f"  Val   samples : {df_val.count():,}")
print(f"  Test  samples : {df_test.count():,}")

# Add a split label column to each dataframe for tracking
df_train = df_train.withColumn("split", F.lit("train"))
df_val   = df_val.withColumn("split",   F.lit("val"))
df_test  = df_test.withColumn("split",  F.lit("test"))

# Combine all splits for global EDA
df_all = df_train.union(df_val).union(df_test)

print(f"  Total samples : {df_all.count():,}")
print("\n  Schema:")
df_all.printSchema()


# -------------
# Data Cleaning
# -------------

print("\n[Step 3] Cleaning data...")

def clean_split(df):
    """
    Apply cleaning steps to a dataframe split:
    - Drop rows with null values in any key column
    - Remove duplicate rows
    - Trim whitespace from all string columns
    - Filter out rows where instruction or output is empty string
    """
    df = df.dropna(subset=["instruction", "input", "output", "answer"])
    df = df.dropDuplicates(["instruction", "input"])
    df = df.withColumn("instruction", F.trim(F.col("instruction")))
    df = df.withColumn("input",       F.trim(F.col("input")))
    df = df.withColumn("output",      F.trim(F.col("output")))
    df = df.withColumn("answer",      F.trim(F.col("answer")))
    df = df.filter(
        (F.length(F.col("instruction")) > 0) &
        (F.length(F.col("output")) > 0)
    )
    return df

df_train_clean = clean_split(df_train)
df_val_clean   = clean_split(df_val)
df_test_clean  = clean_split(df_test)

print(f"  Train after cleaning : {df_train_clean.count():,}")
print(f"  Val   after cleaning : {df_val_clean.count():,}")
print(f"  Test  after cleaning : {df_test_clean.count():,}")


# -------------------
# Feature Engineering
# -------------------

print("\n[Step 4] Adding token length columns...")

# Approximate token length by splitting on whitespace
# This is a simple proxy actual tokenization happens during fine-tuning
def add_token_lengths(df):
    """
    Add approximate token length columns for instruction and output fields.
    Used for EDA and for filtering out abnormally long samples.
    """
    df = df.withColumn(
        "instruction_token_len",
        F.size(F.split(F.col("instruction"), " ")).cast(IntegerType())
    )
    df = df.withColumn(
        "output_token_len",
        F.size(F.split(F.col("output"), " ")).cast(IntegerType())
    )
    df = df.withColumn(
        "total_token_len",
        (F.col("instruction_token_len") + F.col("output_token_len")).cast(IntegerType())
    )
    return df

df_train_clean = add_token_lengths(df_train_clean)
df_val_clean   = add_token_lengths(df_val_clean)
df_test_clean  = add_token_lengths(df_test_clean)


# --------------------------------
# Classify Based On Operation Type
# --------------------------------

print("\n[Step 5] Classifying operation types...")

# Extract the math operation type from the output column
# Each output follows a predictable pattern (e.g. "74 + 97 = 171")
# We classify by detecting the operator symbol in the output field
def classify_operation(df):
    """
    Classify each sample into one of 8 math operation categories
    based on the content of the output column.
    This enables operation-level EDA (label distribution analysis).
    """
    df = df.withColumn(
        "operation_type",
        F.when(F.col("output").contains("^(1/2)") | F.col("output").contains("^(1/2)"), "square_root")
         .when(F.col("output").contains("cube root"), "cube_root")
         .when(F.col("output").contains("^"), "exponent")
         .when(F.col("output").contains("greatest common divisor"), "gcd")
         .when(F.col("output").contains("least common multiple"), "lcm")
         .when(F.col("output").contains(" + "), "addition")
         .when(F.col("output").contains(" - "), "subtraction")
         .when(F.col("output").contains(" x "), "multiplication")
         .when(F.col("output").contains(" / "), "division")
         .otherwise("other")
    )
    return df

df_train_clean = classify_operation(df_train_clean)
df_val_clean   = classify_operation(df_val_clean)
df_test_clean  = classify_operation(df_test_clean)

# Show operation distribution in train set
print("\n  Operation type distribution (train):")
df_train_clean.groupBy("operation_type") \
    .count() \
    .orderBy(F.desc("count")) \
    .show(truncate=False)


# ---------
# EDA Steps
# ---------

print("\n[Step 6] Generating EDA figures...")

# Collect summary stats to driver for plotting
# We sample to keep collection fast on large dataset
SAMPLE_FRACTION = 0.01  # 1% sample for EDA plots (~178k rows)

train_sample = df_train_clean.sample(fraction=SAMPLE_FRACTION, seed=42) \
    .select("instruction_token_len", "output_token_len", "total_token_len",
            "operation_type", "split") \
    .toPandas()

val_sample = df_val_clean.sample(fraction=SAMPLE_FRACTION, seed=42) \
    .select("instruction_token_len", "output_token_len", "total_token_len",
            "operation_type", "split") \
    .toPandas()

test_sample = df_test_clean.sample(fraction=SAMPLE_FRACTION, seed=42) \
    .select("instruction_token_len", "output_token_len", "total_token_len",
            "operation_type", "split") \
    .toPandas()

import pandas as pd
all_sample = pd.concat([train_sample, val_sample, test_sample], ignore_index=True)


# ── Figure 1: Token Length Distribution ──────
print("  Generating Figure 1: Token length distribution...")

fig1, axes = plt.subplots(1, 3, figsize=(15, 5))
fig1.suptitle("Token Length Distribution Across Splits", fontsize=14, fontweight='bold')

for ax, (split_name, split_df) in zip(
    axes,
    [("Train", train_sample), ("Validation", val_sample), ("Test", test_sample)]
):
    ax.hist(split_df["total_token_len"], bins=30, color="#4C72B0", edgecolor="white", alpha=0.85)
    ax.set_title(f"{split_name} Split")
    ax.set_xlabel("Approximate Token Length")
    ax.set_ylabel("Sample Count")
    ax.axvline(split_df["total_token_len"].mean(), color="red",
               linestyle="--", linewidth=1.5, label=f"Mean: {split_df['total_token_len'].mean():.1f}")
    ax.legend(fontsize=9)

plt.tight_layout()
fig1_path = os.path.join(LOCAL_EDA, "fig1_token_length_distribution.png")
plt.savefig(fig1_path, dpi=150, bbox_inches='tight')
plt.close()
print(f"  Saved: {fig1_path}")


# ── Figure 2: Operation Type Distribution ────
print("  Generating Figure 2: Operation type distribution...")

op_counts = all_sample["operation_type"].value_counts()

fig2, ax = plt.subplots(figsize=(10, 6))
colors = ["#4C72B0", "#DD8452", "#55A868", "#C44E52",
          "#8172B3", "#937860", "#DA8BC3", "#8C8C8C", "#CCB974"]
bars = ax.barh(op_counts.index, op_counts.values,
               color=colors[:len(op_counts)], edgecolor="white")
ax.set_title("Operation Type Distribution (All Splits)", fontsize=14, fontweight='bold')
ax.set_xlabel("Sample Count")
ax.set_ylabel("Operation Type")

# Add count labels on bars
for bar, val in zip(bars, op_counts.values):
    ax.text(bar.get_width() + 0.5, bar.get_y() + bar.get_height() / 2,
            f'{val:,}', va='center', fontsize=9)

plt.tight_layout()
fig2_path = os.path.join(LOCAL_EDA, "fig2_operation_type_distribution.png")
plt.savefig(fig2_path, dpi=150, bbox_inches='tight')
plt.close()
print(f"  Saved: {fig2_path}")


# ── Figure 3: Sample Count Per Split ─────────
print("  Generating Figure 3: Sample count per split...")

split_counts = {
    "Train"     : df_train_clean.count(),
    "Validation": df_val_clean.count(),
    "Test"      : df_test_clean.count()
}

fig3, ax = plt.subplots(figsize=(7, 5))
bars = ax.bar(split_counts.keys(), split_counts.values(),
              color=["#4C72B0", "#55A868", "#DD8452"], edgecolor="white", width=0.5)
ax.set_title("Sample Count Per Split", fontsize=14, fontweight='bold')
ax.set_ylabel("Number of Samples")
ax.set_xlabel("Split")

for bar, val in zip(bars, split_counts.values()):
    ax.text(bar.get_x() + bar.get_width() / 2, bar.get_height() + 50000,
            f'{val:,}', ha='center', fontsize=11, fontweight='bold')

# Add percentage labels
total = sum(split_counts.values())
for bar, val in zip(bars, split_counts.values()):
    pct = val / total * 100
    ax.text(bar.get_x() + bar.get_width() / 2,
            bar.get_height() / 2,
            f'{pct:.1f}%', ha='center', va='center',
            fontsize=12, color='white', fontweight='bold')

plt.tight_layout()
fig3_path = os.path.join(LOCAL_EDA, "fig3_sample_count_per_split.png")
plt.savefig(fig3_path, dpi=150, bbox_inches='tight')
plt.close()
print(f"  Saved: {fig3_path}")


# -------------------------------
# Upload EDA Visualizations To S3
# -------------------------------

print("\n[Step 7] Uploading EDA figures to S3...")

s3_client = boto3.client("s3", region_name=REGION)

for fig_file in os.listdir(LOCAL_EDA):
    local_path = os.path.join(LOCAL_EDA, fig_file)
    s3_key     = f"{EDA_PREFIX}/{fig_file}"
    s3_client.upload_file(local_path, BUCKET, s3_key)
    print(f"  Uploaded: s3://{BUCKET}/{s3_key}")


# ---------------
# Save Data To S3
# ---------------

print("\n[Step 8] Saving processed data to S3 as Parquet...")

# Save as Parquet columnar format, efficient for downstream ML training
# Repartition to control output file sizes
df_train_clean.repartition(20).write.mode("overwrite").parquet(TRAIN_OUT)
print(f"  Train saved to: {TRAIN_OUT}")

df_val_clean.repartition(5).write.mode("overwrite").parquet(VAL_OUT)
print(f"  Val   saved to: {VAL_OUT}")

df_test_clean.repartition(5).write.mode("overwrite").parquet(TEST_OUT)
print(f"  Test  saved to: {TEST_OUT}")


# -------
# Summery
# -------

print("\n" + "=" * 60)
print("PREPROCESSING COMPLETE SUMMARY")
print("=" * 60)

print("\n  Token length statistics (train split):")
df_train_clean.select(
    "instruction_token_len", "output_token_len", "total_token_len"
).describe().show()

print(f"\n  Output locations:")
print(f"    Processed train : {TRAIN_OUT}")
print(f"    Processed val   : {VAL_OUT}")
print(f"    Processed test  : {TEST_OUT}")
print(f"    EDA figures     : s3://{BUCKET}/{EDA_PREFIX}/")

print("\n  Split sizes:")
for split_name, count in split_counts.items():
    print(f"    {split_name:<12}: {count:>12,} samples ({count/total*100:.1f}%)")

print("\n" + "=" * 60)
print("All steps completed successfully!")
print("=" * 60)

# Stop Spark session
spark.stop()
