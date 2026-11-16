import enum


class Platform(enum.StrEnum):
    ANDROID = "ANDROID"
    IOS = "IOS"


class MemberRole(enum.StrEnum):
    OWNER = "OWNER"
    MEMBER = "MEMBER"


class SplitType(enum.StrEnum):
    EQUAL = "EQUAL"
    RATIO = "RATIO"
    ITEMIZED = "ITEMIZED"


class OcrEngine(enum.StrEnum):
    MLKIT = "MLKIT"
    TESSERACT = "TESSERACT"


class PaymentStatus(enum.StrEnum):
    PENDING = "PENDING"
    SUCCEEDED = "SUCCEEDED"
    FAILED = "FAILED"
