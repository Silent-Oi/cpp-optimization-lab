#include <crt/host_defines.h>
#include <cuda_heat_diffusion.h>
#include <cuda_runtime.h>
#include <cuda_runtime_api.h>
#include <device_launch_parameters.h>
#include <driver_types.h>
#include <vector_types.h>

#include <cstdio>
#include <stdexcept>
#include <vector>

#include "heat_diffusion.h"
#include "state.h"

namespace {

__global__ void heat_diffusion_step_kernel(double* old_temperature, double* new_temperature,
                                           const int number_x, const int number_y, const double rx,
                                           const double ry, const double rc) {
    int index = blockIdx.x * blockDim.x + threadIdx.x;
    int i = index % number_x;
    int j = (index - i) / number_x;

    if (i > 0 && i < number_x - 1 && j > 0 && j < number_y - 1) {
        double orign_temperature = old_temperature[index];
        double left_temperature = old_temperature[index - 1];
        double right_temperature = old_temperature[index + 1];
        double down_temperature = old_temperature[index - number_x];
        double up_temperature = old_temperature[index + number_x];

        new_temperature[index] = rc * orign_temperature +
                                 rx * (right_temperature + left_temperature) +
                                 ry * (up_temperature + down_temperature);
    }
}

__global__ void heat_diffusion_step_tiled_kernel(double* old_temperature, double* new_temperature,
                                                 const std::size_t number_x,
                                                 const std::size_t number_y, const double rx,
                                                 const double ry, const double rc) {
    __shared__ double tile[6][34];

    const int i = blockIdx.x * blockDim.x + threadIdx.x;
    const int j = blockIdx.y * blockDim.y + threadIdx.y;

    const int ti = threadIdx.x;
    const int tj = threadIdx.y;

    const std::size_t index = j * number_x + i;

    if (ti > 0 && ti < 31 && tj > 0 && tj < 3 && i < number_x && j < number_y) {
        tile[tj + 1][ti + 1] = old_temperature[index];
    }

    if (tj == 0 && i < number_x && j < number_y) {
        if (j > 0) {
            tile[tj][ti + 1] = old_temperature[index - number_x];
        }
        tile[tj + 1][ti + 1] = old_temperature[index];
    }

    if (ti == 31 && i < number_x && j < number_y) {
        if (i < number_x - 1) {
            tile[tj + 1][ti + 2] = old_temperature[index + 1];
        }
        tile[tj + 1][ti + 1] = old_temperature[index];
    }

    if (tj == 3 && i < number_x && j < number_y) {
        if (j < number_y - 1) {
            tile[tj + 2][ti + 1] = old_temperature[index + number_x];
        }
        tile[tj + 1][ti + 1] = old_temperature[index];
    }

    if (ti == 0 && i < number_x && j < number_y) {
        if (i > 0) {
            tile[tj + 1][ti] = old_temperature[index - 1];
        }
        tile[tj + 1][ti + 1] = old_temperature[index];
    }

    __syncthreads();

    if (i > 0 && i < number_x - 1 && j > 0 && j < number_y - 1) {
        double orign_temperature = tile[tj + 1][ti + 1];
        double left_temperature = tile[tj + 1][ti];
        double right_temperature = tile[tj + 1][ti + 2];
        double down_temperature = tile[tj + 2][ti + 1];
        double up_temperature = tile[tj][ti + 1];

        new_temperature[index] = rc * orign_temperature +
                                 rx * (right_temperature + left_temperature) +
                                 ry * (up_temperature + down_temperature);
    }
}


}  // namespace

namespace heat_diffusion {

void launch_heat_diffusion_step(heat_diffusion::Grid2D& grid, NuemricalWorkspace& workspace,
                                double*& old_temperature, double*& new_temperature,
                                const int block_count, const int threads_per_block, const int step,
                                cudaStream_t stream) {
    const int number_y = grid.ny;
    const int number_x = grid.nx;
    const double rx = workspace.rx;
    const double ry = workspace.ry;
    const double rc = workspace.rc;

    if (step % 2 == 0) {
        heat_diffusion_step_kernel<<<block_count, threads_per_block, 0, stream>>>(
            old_temperature, new_temperature, number_x, number_y, rx, ry, rc);
    } else {
        heat_diffusion_step_kernel<<<block_count, threads_per_block, 0, stream>>>(
            new_temperature, old_temperature, number_x, number_y, rx, ry, rc);
    }
}

void launch_heat_diffusion_step_tiled(heat_diffusion::Grid2D& grid, NuemricalWorkspace& workspace,
                                      double*& old_temperature, double*& new_temperature,
                                      const dim3 gird, const dim3 block, const int step,
                                      cudaStream_t stream) {
    const std::size_t number_y = grid.ny;
    const std::size_t number_x = grid.nx;
    const double rx = workspace.rx;
    const double ry = workspace.ry;
    const double rc = workspace.rc;

    if (step % 2 == 0) {
        heat_diffusion_step_tiled_kernel<<<gird, block, 0, stream>>>(
            old_temperature, new_temperature, number_x, number_y, rx, ry, rc);
    } else {
        heat_diffusion_step_tiled_kernel<<<gird, block, 0, stream>>>(
            new_temperature, old_temperature, number_x, number_y, rx, ry, rc);
    }
}

void TemperatureField::numerical_solve_step_cuda(NuemricalWorkspace& workspace,
                                                 double*& old_temperature, double*& new_temperature,
                                                 const int block_count, const int threads_per_block,
                                                 const int step, cudaStream_t stream) {
    launch_heat_diffusion_step(grid_, workspace, old_temperature, new_temperature, block_count,
                               threads_per_block, step, stream);
}

void TemperatureField::numerical_solve_step_cuda_tiled(NuemricalWorkspace& workspace,
                                                       double*& old_temperature,
                                                       double*& new_temperature, const dim3 gird,
                                                       const dim3 block, const int step,
                                                       cudaStream_t stream) {
    launch_heat_diffusion_step_tiled(grid_, workspace, old_temperature, new_temperature, gird,
                                     block, step, stream);
}

float TemperatureField::numerical_solve_cuda_tiled(NuemricalWorkspace& workspace, const int steps) {
    if (steps < 0) {
        throw std::invalid_argument("step must be non-negative");
    }

    const std::size_t number_y = grid_.ny;
    const std::size_t number_x = grid_.nx;

    std::size_t temperature_bytes = temperature_.size() * sizeof(double);
    double* old_temperature = nullptr;
    double* new_temperature = nullptr;

    const std::size_t block_row_count = number_y / 4 + (number_y % 4 == 0 ? 0 : 1);
    const std::size_t block_column_count = number_x / 32 + (number_x % 32 == 0 ? 0 : 1);

    const dim3 gird(block_column_count, block_row_count);
    const dim3 block(32, 4);

    cudaError_t status = cudaMalloc(&old_temperature, temperature_bytes);
    status = cudaMalloc(&new_temperature, temperature_bytes);

    status =
        cudaMemcpy(old_temperature, temperature_.data(), temperature_bytes, cudaMemcpyHostToDevice);
    status = cudaMemset(new_temperature, 0, temperature_bytes);

    cudaStream_t stream;
    cudaStreamCreate(&stream);
    cudaGraph_t graph;
    cudaGraphExec_t graph_exec;
    cudaStreamBeginCapture(stream, cudaStreamCaptureModeGlobal);

    for (std::size_t i = 0; i < steps; ++i) {
        numerical_solve_step_cuda_tiled(workspace, old_temperature, new_temperature, gird, block, i,
                                        stream);
    }

    cudaStreamEndCapture(stream, &graph);
    cudaGraphInstantiate(&graph_exec, graph, 0);

    cudaEvent_t start, stop;
    cudaEventCreate(&start);
    cudaEventCreate(&stop);

    cudaEventRecord(start, stream);

    status = cudaGraphLaunch(graph_exec, stream);

    cudaEventRecord(stop, stream);
    status = cudaEventSynchronize(stop);

    float elapsed_ms = 0.0f;
    status = cudaEventElapsedTime(&elapsed_ms, start, stop);

    cudaGraphExecDestroy(graph_exec);
    cudaGraphDestroy(graph);
    cudaStreamDestroy(stream);
    cudaEventDestroy(start);
    cudaEventDestroy(stop);

    if (steps % 2 != 0) {
        status = cudaMemcpy(workspace.temperature_cache.data(), new_temperature, temperature_bytes,
                            cudaMemcpyDeviceToHost);
        if (status != cudaSuccess) {
            printf("%s\n", cudaGetErrorString(status));
            cudaFree(old_temperature);
            cudaFree(new_temperature);
            throw std::invalid_argument("报错了");
        }
        temperature_.swap(workspace.temperature_cache);

    } else {
        status = cudaMemcpy(temperature_.data(), old_temperature, temperature_bytes,
                            cudaMemcpyDeviceToHost);
        if (status != cudaSuccess) {
            printf("%s\n", cudaGetErrorString(status));
            cudaFree(old_temperature);
            cudaFree(new_temperature);
            throw std::invalid_argument("报错了");
        }
    }
    cudaFree(old_temperature);
    cudaFree(new_temperature);

    float elapsed_ns = elapsed_ms * 1e6;

    return elapsed_ns;
}

float TemperatureField::numerical_solve_cuda(NuemricalWorkspace& workspace, const int steps,
                                             const int threads_per_block) {
    if (threads_per_block <= 0 || threads_per_block > 1024) {
        throw std::invalid_argument("线程数超了");
    }

    if (steps < 0) {
        throw std::invalid_argument("step must be non-negative");
    }

    const int number_y = grid_.ny;
    const int number_x = grid_.nx;

    std::size_t temperature_bytes = temperature_.size() * sizeof(double);
    double* old_temperature = nullptr;
    double* new_temperature = nullptr;
    const int block_count = (number_y * number_x + threads_per_block - 1) / threads_per_block;

    cudaError_t status = cudaMalloc(&old_temperature, temperature_bytes);
    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        throw std::invalid_argument("报错了");
    }

    status = cudaMalloc(&new_temperature, temperature_bytes);
    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        throw std::invalid_argument("报错了");
    }

    status =
        cudaMemcpy(old_temperature, temperature_.data(), temperature_bytes, cudaMemcpyHostToDevice);
    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        throw std::invalid_argument("报错了");
    }

    status = cudaMemset(new_temperature, 0, temperature_bytes);
    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        throw std::invalid_argument("报错了");
    }

    cudaStream_t stream;
    cudaStreamCreate(&stream);
    cudaGraph_t graph;
    cudaGraphExec_t graph_exec;
    cudaStreamBeginCapture(stream, cudaStreamCaptureModeGlobal);

    for (std::size_t i = 0; i < steps; ++i) {
        numerical_solve_step_cuda(workspace, old_temperature, new_temperature, block_count,
                                  threads_per_block, i, stream);
    }

    cudaStreamEndCapture(stream, &graph);
    cudaGraphInstantiate(&graph_exec, graph, 0);

    cudaEvent_t start, stop;
    cudaEventCreate(&start);
    cudaEventCreate(&stop);

    cudaEventRecord(start, stream);

    status = cudaGraphLaunch(graph_exec, stream);

    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        cudaEventDestroy(start);
        cudaEventDestroy(stop);
        cudaGraphExecDestroy(graph_exec);
        cudaGraphDestroy(graph);
        cudaStreamDestroy(stream);
        throw std::runtime_error("图提交出错");
    }

    cudaEventRecord(stop, stream);
    status = cudaEventSynchronize(stop);
    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        cudaEventDestroy(start);
        cudaEventDestroy(stop);
        cudaGraphExecDestroy(graph_exec);
        cudaGraphDestroy(graph);
        cudaStreamDestroy(stream);
        throw std::runtime_error("同步出错");
    }

    float elapsed_ms = 0.0f;
    status = cudaEventElapsedTime(&elapsed_ms, start, stop);

    if (status != cudaSuccess) {
        printf("%s\n", cudaGetErrorString(status));
        cudaFree(old_temperature);
        cudaFree(new_temperature);
        cudaEventDestroy(start);
        cudaEventDestroy(stop);
        cudaGraphExecDestroy(graph_exec);
        cudaGraphDestroy(graph);
        cudaStreamDestroy(stream);
        throw std::runtime_error("计时出错");
    }
    cudaGraphExecDestroy(graph_exec);
    cudaGraphDestroy(graph);
    cudaStreamDestroy(stream);
    cudaEventDestroy(start);
    cudaEventDestroy(stop);

    if (steps % 2 != 0) {
        status = cudaMemcpy(workspace.temperature_cache.data(), new_temperature, temperature_bytes,
                            cudaMemcpyDeviceToHost);
        if (status != cudaSuccess) {
            printf("%s\n", cudaGetErrorString(status));
            cudaFree(old_temperature);
            cudaFree(new_temperature);
            throw std::invalid_argument("报错了");
        }
        temperature_.swap(workspace.temperature_cache);

    } else {
        status = cudaMemcpy(temperature_.data(), old_temperature, temperature_bytes,
                            cudaMemcpyDeviceToHost);
        if (status != cudaSuccess) {
            printf("%s\n", cudaGetErrorString(status));
            cudaFree(old_temperature);
            cudaFree(new_temperature);
            throw std::invalid_argument("报错了");
        }
    }
    cudaFree(old_temperature);
    cudaFree(new_temperature);

    float elapsed_ns = elapsed_ms * 1e6;

    return elapsed_ns;
}

}  // namespace heat_diffusion
