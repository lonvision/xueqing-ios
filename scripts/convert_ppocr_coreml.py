"""把 PaddleOCR PP-OCRv5 手机版 ONNX 模型转成 Core ML（XueQing/Resources/OCR/*.mlpackage）。

只在更新模型时需要运行，平时编译不需要。Linux / macOS 都可以：

    python3 -m venv venv
    ./venv/bin/pip install --index-url https://download.pytorch.org/whl/cpu torch==2.7.0 torchvision==0.22.0
    ./venv/bin/pip install onnx onnx2torch onnxruntime coremltools
    ./venv/bin/python scripts/convert_ppocr_coreml.py <det.onnx> <rec.onnx> <输出目录>

ONNX 模型来自 RapidOCR（PaddleOCR 官方模型的 ONNX 版本，Apache-2.0）：
    https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/master/onnx/PP-OCRv5/det/ch_PP-OCRv5_det_mobile.onnx
      sha256 4d97c44a20d30a81aad087d6a396b08f786c4635742afc391f6621f5c6ae78ae
    https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/master/onnx/PP-OCRv5/rec/ch_PP-OCRv5_rec_mobile.onnx
      sha256 5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5
字典 ppocrv5_dict.txt 来自 PaddleOCR 仓库 ppocr/utils/dict/ppocrv5_dict.txt。
"""
import sys
import numpy as np
import onnx
import onnxruntime as ort
import torch
import coremltools as ct
from onnx2torch import convert
from onnx2torch.node_converters import shape as S, reshape as R


# onnx2torch 的 Shape / Reshape 在 trace 时会把尺寸写死，识别模型的输入宽度可变，这里改成动态
def _shape_forward(self, x):
    return torch._shape_as_tensor(x)[self._start:self._end]


def _reshape_forward(self, x, shape):
    dims = []
    for i in range(shape.shape[0]):
        d = shape[i]
        if int(d) == 0:
            d = torch._shape_as_tensor(x)[i]
        dims.append(d)
    return torch.reshape(x, dims)


S.OnnxShape.forward = _shape_forward
R.OnnxReshape.forward = _reshape_forward


def build(onnx_path, trace_shape, test_shapes, ml_shape, out_name, title, save_path):
    model = convert(onnx.load(onnx_path)).eval()
    traced = torch.jit.trace(model, torch.rand(*trace_shape), check_trace=False)
    sess = ort.InferenceSession(onnx_path)
    for shp in test_shapes:
        x = np.random.rand(*shp).astype(np.float32) * 2 - 1
        ref = sess.run(None, {'x': x})[0]
        with torch.no_grad():
            out = traced(torch.from_numpy(x)).numpy()
        assert out.shape == ref.shape, (shp, out.shape, ref.shape)
        print(title, shp, 'max diff', float(np.abs(out - ref).max()))
    ml = ct.convert(traced, inputs=[ct.TensorType(name='x', shape=ml_shape)],
                    outputs=[ct.TensorType(name=out_name)], convert_to='mlprogram',
                    compute_precision=ct.precision.FLOAT32,
                    minimum_deployment_target=ct.target.iOS17)
    ml.short_description = title
    ml.license = 'Apache-2.0 (PaddleOCR)'
    ml.save(save_path)


if __name__ == '__main__':
    det_path, rec_path, out_dir = sys.argv[1:4]
    build(det_path, (1, 3, 640, 640), [(1, 3, 320, 960), (1, 3, 1280, 736)],
          (1, 3, ct.RangeDim(32, 1280, 640), ct.RangeDim(32, 1280, 640)),
          'prob', 'PaddleOCR PP-OCRv5 mobile det', f'{out_dir}/PPOCRDet.mlpackage')
    build(rec_path, (1, 3, 48, 320), [(1, 3, 48, 800), (1, 3, 48, 96)],
          (1, 3, 48, ct.RangeDim(48, 3200, 320)),
          'logits', 'PaddleOCR PP-OCRv5 mobile rec', f'{out_dir}/PPOCRRec.mlpackage')
