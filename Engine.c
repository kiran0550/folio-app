#include "Engine.h"
#include "llama.h"
#include <string.h>

// Raw backend messages can include local paths. Report only our own events.
static void discard_backend_log(enum ggml_log_level level, const char *text, void *data) {}

// Called serially. Keep only model weights between requests.
const char *generate(const char *path, const char *prompt, char *out, int capacity, FolioProgress report, bool *overflow) {
    *overflow = false;
    static struct llama_model *model;
    if (!model) {
        report("Loading Qwen3 4B on CPU", -1);
        llama_log_set(discard_backend_log, NULL);
        llama_backend_init();
        struct llama_model_params mp = llama_model_default_params();
        static ggml_backend_dev_t cpu_only[] = {NULL};
        mp.devices = cpu_only;
        mp.n_gpu_layers = 0;
        model = llama_model_load_from_file(path, mp);
        if (!model) return "Cannot load the bundled model. Rebuild the app.";
        report("Model ready", -1);
    } else {
        report("Reusing loaded model", -1);
    }
    const struct llama_vocab *v = llama_model_get_vocab(model);
    llama_token tokens[8192];
    int count = llama_tokenize(v, prompt, strlen(prompt), tokens, 8192, true, true);
    *overflow = count < 0 || count > 8192 - 768;
    if (*overflow || count == 0) return "Too much text. Try a shorter question or fewer documents.";
    report("Processing prompt", count);
    struct llama_context_params cp = llama_context_default_params();
    cp.offload_kqv = false; cp.n_ctx = 8192;
    cp.n_batch = 512;
    struct llama_context *ctx = llama_init_from_model(model, cp);
    if (!ctx) return "Unable to allocate model memory.";
    struct llama_sampler *sampler = llama_sampler_init_greedy();
    const char *error = "Could not process this question.";
    for (int i=0; i<count; i+=512) {
        if (llama_decode(ctx, llama_batch_get_one(tokens+i, count-i>512?512:count-i))) goto finish;
    }
    report("Generating answer", 0);
    int used = 0;
    for (int i=0; i<768; i++) {
        llama_token token = llama_sampler_sample(sampler, ctx, -1);
        if (llama_vocab_is_eog(v, token)) { report("Generation complete", i); error = NULL; break; }
        int len = llama_token_to_piece(v, token, out+used, capacity-used-1, 0, false);
        if (len < 0) goto finish;
        used += len;
        out[used] = 0;
        if (llama_decode(ctx, llama_batch_get_one(&token, 1))) goto finish;
        if ((i+1)%64 == 0) report("Generating answer", i+1);
        if (i==767 && capacity-used>24) { report("Answer truncated", i+1); strcpy(out+used,"\n[Answer truncated]"); error=NULL; }
    }
finish:
    llama_sampler_free(sampler);
    llama_free(ctx);
    return error;
}
