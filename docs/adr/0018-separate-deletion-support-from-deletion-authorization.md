# Separate deletion support from deletion authorization

A customer who loses access to the Original sign-in method can open a Deletion support request after proving control of a linked secondary method. This gives the customer a way to contact support while preserving the stronger authorization required for account deletion. Staff can read the case using separate staff credentials and an audit record committed before disclosure.

Staff verification and the customer's explicit confirmation will need their own approved workflow before they can authorize execution. The emailed reference identifies the case, while the customer's App session and the staff member's audited permission govern access to it. [Milestone 3 plan](../plans/nestjs-api.md#third-milestone--staff-access-and-deletion-support-requests)

The approved follow-on uses one authorized staff verification and an independent customer confirmation in the app. The user confirms with a fresh proof of the exact linked method that opened the case. The confirmation window ends at the earlier of 24 hours after verification or seven days after opening. This preserves a way to request deletion when the Original sign-in method is lost, while a staff action or possession of the emailed reference grants no authority to delete. [Support execution plan](../plans/nestjs-api.md#milestone-5--support-execution-and-admin-operations)
