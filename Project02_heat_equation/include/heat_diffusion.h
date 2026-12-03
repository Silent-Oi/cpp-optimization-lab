#pragma once
#include <cuda_runtime_api.h>

#include <barrier>
#include <vector>

#include "state.h"

namespace heat_diffusion {

// ---- 创建温度场 --------------------------------------------------------------

class TemperatureField {
   public:
    TemperatureField(const Grid2D grid, InitialField initial_field_type,
                     double initial_temperature);
    NuemricalWorkspace make_numerical_workspace(double thermal_diffusivity, double dt) const;
    const Grid2D& get_grid() const;
    std::vector<double>& get_temperature();
    const std::vector<double>& get_temperature() const;

    void numerical_solve_step(NuemricalWorkspace& workspace);

    void numerical_solve_step_cuda(NuemricalWorkspace& workspace, double*& old_temperature,
                                   double*& new_temperature, const int block_count,
                                   const int threads_per_block, const int step,
                                   cudaStream_t stream);

    void numerical_solve_step_cuda_tiled(NuemricalWorkspace& workspace, double*& old_temperature,
                                         double*& new_temperature, const dim3 gird,
                                         const dim3 block, const int step, cudaStream_t stream);

    void numerical_solve_step(NuemricalWorkspace& workspace, const std::size_t begin,
                              const std::size_t end);

    void numerical_solve_step_column_strips(NuemricalWorkspace& workspace, const std::size_t begin,
                                            const std::size_t end);

    void numerical_solve(NuemricalWorkspace& workspace, const int steps);
    void numerical_solve_column_strips(NuemricalWorkspace& workspace, const int steps,
                                       const std::size_t column_strip_count);

    float numerical_solve_cuda_tiled(NuemricalWorkspace& workspace, const int steps);

    float numerical_solve_cuda(NuemricalWorkspace& workspace, const int steps,
                               const int threads_per_block);
    void analytical_solve(const double thermal_diffusivity, const double time);

    void numerical_solve_parallel(NuemricalWorkspace& workspace, const int steps,
                                  const std::size_t thread_count);

   private:
    Grid2D grid_;
    std::vector<double> temperature_;
};

}  // namespace heat_diffusion
