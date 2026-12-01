# C++ Optimization Lab

> A project-based C++ lab for numerical computing, CPU/GPU performance, and graphics.

这是一个以实际程序为载体，逐步学习 **现代 C++、数值计算、CPU/GPU 性能优化与图形学** 的长期项目。

## 能力目标

本仓库围绕两个方向展开：

- **稀疏矩阵与高性能计算**：数值方法、稀疏数据结构、迭代求解、内存访问与 CPU/GPU 并行计算。
- **路径追踪与图形渲染**：几何求交、光照与采样、图像生成、空间加速结构与并行渲染。

P3 研究磁光光子晶体的单向边缘态，将高性能稀疏求解用于电磁频谱与能流可视化。P4 开发一个高性能路径追踪器，在同一作品中学习光照传输、采样、几何加速和并行渲染。

## 当前项目

### [Project01 — Batch Oscillator](Project01_batch_oscillator/README.md)

批量计算大量参数不同的欠阻尼振子，包含 AoS/SoA、自动向量化、简单多线程、五组性能实验和相空间显示。已于 2026-10-09 正式结束，详见[项目评价与已知局限](Project01_batch_oscillator/docs/project_evaluation.md)。

当前推进 [Project02 — CPU/CUDA Heat Equation](Project02_heat_equation/README.md)。CPU 单线程、多线程与 CUDA 后端均已实现，可在交互窗口中对温度场进行单点加热或冷却。前五阶段已完成，第六阶段研究五点差分在 CPU 与 CUDA 上的空间和时间分块。构建 Project02 需要 CUDA Toolkit。

## 技术路线

CUDA 从 P2 的规则网格扩散延伸到 P3 的稀疏电磁求解与 P4 的并行渲染。各项目的目标与当前进度见[技术路线](docs/roadmap.md)。

## 仓库结构

```text
cpp-optimization-lab/
├─ Project00_common/             # 公共组件入口
├─ Project01_batch_oscillator/   # 欠阻尼振子
├─ Project02_heat_equation/     # CPU/CUDA 热扩散（前五阶段完成）
├─ docs/
│  └─ roadmap.md                 # 总体技术路线
├─ CMakeLists.txt
└─ CMakeSettings.json
```

每个子项目通常包含：

```text
ProjectXX/
├─ include/       # 公共接口
├─ src/           # 核心实现
├─ apps/          # 可执行程序
├─ tests/         # 正确性测试
├─ benchmarks/    # 性能测试
├─ docs/          # 项目相关文档
├─ visualizer/    # 可视化
└─ CMakeLists.txt
```

## 构建

项目使用 C++20 和 CMake。

```bash
cmake -S . -B build
cmake --build build --config Release
```

当前主要开发环境：

- C++20
- CMake 3.20+
- Visual Studio / MSVC x64
- Windows 10 / 11

## 项目状态

项目仍在持续开发中。实现、接口与目录结构会随着技术路线推进而演化。
